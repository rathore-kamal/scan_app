import 'dart:typed_data';
import 'dart:math';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:camera/camera.dart';
import 'dart:io';

// FrameSample — one 72×72 RGB face crop stored as Float32List (length 15552)
class FrameSample {
  final Float32List pixels; // 72 * 72 * 3, normalized 0-1
  final DateTime timestamp;
  FrameSample(this.pixels, this.timestamp);
}

// FaceFrameExtractor — crops a 72×72 RGB patch from a raw CameraImage
class FaceFrameExtractor {
  static const int targetSize = 72;

  static FrameSample? extract(CameraImage image, Rect faceRect) {
    if (faceRect.left.isNaN ||
        faceRect.top.isNaN ||
        faceRect.right.isNaN ||
        faceRect.bottom.isNaN ||
        faceRect.width <= 0 ||
        faceRect.height <= 0) {
      return null;
    }
    try {
      return Platform.isIOS
          ? _extractBGRA(image, faceRect)
          : _extractNV21(image, faceRect);
    } catch (e) {
      debugPrint('FaceFrameExtractor error: $e');
      return null;
    }
  }

  static FrameSample? _extractNV21(CameraImage image, Rect faceRect) {
    final imgW = image.width;
    final imgH = image.height;

    final left = (faceRect.left * imgW).clamp(0, imgW - 1).toInt();
    final top = (faceRect.top * imgH).clamp(0, imgH - 1).toInt();
    final right = (faceRect.right * imgW).clamp(0, imgW - 1).toInt();
    final bottom = (faceRect.bottom * imgH).clamp(0, imgH - 1).toInt();
    final roiW = (right - left).clamp(1, imgW);
    final roiH = (bottom - top).clamp(1, imgH);

    final yBytes = image.planes[0].bytes;
    final uvBytes = image.planes.length > 1
        ? image.planes[1].bytes
        : image.planes[0].bytes;
    final yStride = image.planes[0].bytesPerRow;
    final uvStride = image.planes.length > 1
        ? image.planes[1].bytesPerRow
        : imgW;
    final uvPixel = image.planes.length > 1
        ? (image.planes[1].bytesPerPixel ?? 2)
        : 2;
    final uvBase = image.planes.length == 1 ? imgW * imgH : 0;

    final pixels = Float32List(targetSize * targetSize * 3);
    for (int py = 0; py < targetSize; py++) {
      for (int px = 0; px < targetSize; px++) {
        final srcX = left + (px * roiW / targetSize).round().clamp(0, roiW - 1);
        final srcY = top + (py * roiH / targetSize).round().clamp(0, roiH - 1);
        final yi = srcY * yStride + srcX;
        if (yi >= yBytes.length) continue;
        final uvIdx = uvBase + (srcY ~/ 2) * uvStride + (srcX ~/ 2) * uvPixel;
        if (uvIdx + 1 >= uvBytes.length) continue;
        final Y = yBytes[yi].toDouble();
        final V = uvBytes[uvIdx].toDouble();
        final U = uvBytes[uvIdx + 1].toDouble();
        final idx = (py * targetSize + px) * 3;
        pixels[idx] = ((Y + 1.370705 * (V - 128)) / 255.0).clamp(0.0, 1.0);
        pixels[idx +
            1] = ((Y - 0.337633 * (U - 128) - 0.698001 * (V - 128)) / 255.0)
            .clamp(0.0, 1.0);
        pixels[idx + 2] = ((Y + 1.732446 * (U - 128)) / 255.0).clamp(0.0, 1.0);
      }
    }
    return FrameSample(pixels, DateTime.now());
  }

  static FrameSample? _extractBGRA(CameraImage image, Rect faceRect) {
    final imgW = image.width;
    final imgH = image.height;
    final left = (faceRect.left * imgW).clamp(0, imgW - 1).toInt();
    final top = (faceRect.top * imgH).clamp(0, imgH - 1).toInt();
    final right = (faceRect.right * imgW).clamp(0, imgW - 1).toInt();
    final bottom = (faceRect.bottom * imgH).clamp(0, imgH - 1).toInt();
    final roiW = (right - left).clamp(1, imgW);
    final roiH = (bottom - top).clamp(1, imgH);

    final plane = image.planes[0];
    final stride = plane.bytesPerRow;
    final bytes = plane.bytes;
    final pixels = Float32List(targetSize * targetSize * 3);

    for (int py = 0; py < targetSize; py++) {
      for (int px = 0; px < targetSize; px++) {
        final srcX = left + (px * roiW / targetSize).round().clamp(0, roiW - 1);
        final srcY = top + (py * roiH / targetSize).round().clamp(0, roiH - 1);
        final idx4 = srcY * stride + srcX * 4;
        if (idx4 + 3 >= bytes.length) continue;
        final idx = (py * targetSize + px) * 3;
        pixels[idx] = bytes[idx4 + 2] / 255.0; // R
        pixels[idx + 1] = bytes[idx4 + 1] / 255.0; // G
        pixels[idx + 2] = bytes[idx4 + 0] / 255.0; // B
      }
    }
    return FrameSample(pixels, DateTime.now());
  }
}

// TscanRunner — runs TSCAN TFLite model with validated RawDiff preprocessing
//
// VALIDATED in Python (5/5 BPM accuracy, HRV distinguishable):
//   - Preprocessing  : RawDiff  (diff = curr−prev, raw = curr)
//   - FPS            : 30.0     (match actual camera fps before frame-skip)
//   - BPM method     : Welch FFT
//   - Peak smoothing : window=7 moving-average
//   - Min peak dist  : fps × 60 / 180

class TscanRunner {
  static Interpreter? _interpreter;
  static const int frameDepth = 20;
  static const int imgSize = 72;
  static const int channels = 6; // 3 diff + 3 raw

  // ── CRITICAL: use 30.0 — Python test proved fps=10 gives wrong BPM ────────
  // Your camera runs at 30fps. Even though you skip 2 out of 3 frames before
  // calling processFrame(), the TFLite model was trained on 30fps video.
  // The model's internal temporal structure (conv kernels, etc.) expects
  // adjacent frames ~33ms apart.  Telling the FFT "fps=10" would shift every
  // BPM estimate by a factor of 3 (e.g. 75 BPM → 25 BPM).
  // Python test confirmed: fps=30.0 → 5/5 PASS, fps=10.0 → wrong results.

  static const double effectiveFps = 30.0;
  static bool get isLoaded => _interpreter != null;

  static Future<void> init() async {
    try {
      debugPrint('interpreter loaded ~~~');
      Interpreter? interp;
      try {
        // GPU: 40ms per call × 94 calls = ~4 seconds total
        final gpu = GpuDelegateV2(
          options: GpuDelegateOptionsV2(isPrecisionLossAllowed: true),
        );
        interp = await Interpreter.fromAsset(
          'assets/models/ts_can.tflite',
          options: InterpreterOptions()..addDelegate(gpu),
        );
        debugPrint('✅ TSCAN on GPU');
      } catch (_) {
        // CPU fallback: 4 threads
        debugPrint('interpreter catch not load  ~~~~');
        interp = await Interpreter.fromAsset(
          'assets/models/ts_can.tflite',
          options: InterpreterOptions()..threads = 2,
        );
        debugPrint('✅ TSCAN on CPU 4 threads');
      }
      debugPrint('interpreter catch is not loaded ~~~~ $_interpreter');
      _interpreter = interp;
      debugPrint('interpreter catch is not loaded ~~~~ $_interpreter');
    } catch (e) {
      debugPrint('❌ $e');
    }
  }

  //  static Future<void> init() async {
  //    try {
  //     debugPrint('interpreter loaded ~~~~');
  //      _interpreter = await Interpreter.fromAsset(
  //        'assets/models/ts_can.tflite',
  //        options: InterpreterOptions()..threads = 4,
  //      );
  //      debugPrint('✅ TscanRunner loaded');
  //      debugPrint('   Input  shape: ${_interpreter!.getInputTensor(0).shape}');
  //      debugPrint('   Output shape: ${_interpreter!.getOutputTensor(0).shape}');
  //    } catch (e) {
  //      debugPrint('❌ TscanRunner init error: $e');
  //    }
  //  }

  /// Build [20,6,72,72] tensor using RawDiff preprocessing (validated in Python).
  /// diff channels (0-2) = curr − prev (unclamped float difference)
  /// raw  channels (3-5) = curr pixel value (0-1)
  static List<double>? runOnFrames(List<FrameSample> frames) {
    if (_interpreter == null) {
      debugPrint('Model not loaded');
      return null;
    }
    if (frames.length < frameDepth) {
      debugPrint('Not enough frames: ${frames.length}');
      return null;
    }

    final start = frames.length - frameDepth;
    const pixels = imgSize * imgSize;
    final data = Float32List(frameDepth * channels * pixels);

    for (int f = 0; f < frameDepth; f++) {
      final curr = frames[start + f].pixels;
      final prev = frames[start + (f > 0 ? f - 1 : 0)].pixels;
      final base = f * channels * pixels;

      for (int p = 0; p < pixels; p++) {
        final ri = p * 3;
        final gi = p * 3 + 1;
        final bi = p * 3 + 2;
        // RawDiff — validated correct
        data[base + 0 * pixels + p] = curr[ri] - prev[ri];
        data[base + 1 * pixels + p] = curr[gi] - prev[gi];
        data[base + 2 * pixels + p] = curr[bi] - prev[bi];
        data[base + 3 * pixels + p] = curr[ri];
        data[base + 4 * pixels + p] = curr[gi];
        data[base + 5 * pixels + p] = curr[bi];
      }
    }

    try {
      final input = data.reshape([frameDepth, channels, imgSize, imgSize]);
      final output = List.generate(frameDepth, (_) => List.filled(1, 0.0));
      _interpreter!.run(input, output);
      final result = output.map((e) => e[0] as double).toList();
      debugPrint(
        '✅ TSCAN variance: ${_variance(result).toStringAsFixed(6)} '
        'first5: ${result.take(5).map((v) => v.toStringAsFixed(3)).toList()}',
      );

      return result;
    } catch (e) {
      debugPrint('TscanRunner inference error: $e');
      return null;
    }
  }

  static double _variance(List<double> v) {
    final m = v.reduce((a, b) => a + b) / v.length;
    return v.map((x) => (x - m) * (x - m)).reduce((a, b) => a + b) / v.length;
  }

  static void dispose() => _interpreter?.close();
}
