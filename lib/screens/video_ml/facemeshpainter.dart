import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_mesh_detection/google_mlkit_face_mesh_detection.dart';
import 'package:health_app/screens/model/rppg_model.dart';
import 'package:health_app/screens/model/tscan_runner.dart';
import 'package:health_app/screens/signal/signal_processor.dart';
import 'package:health_app/screens/video_ml/framepreviewscreen.dart';
import 'package:health_app/screens/widgets/live_bpm_pill.dart';
import 'package:health_app/screens/widgets/quality_bar.dart';
import 'package:health_app/screens/widgets/result_cart.dart';
import 'package:health_app/screens/widgets/roi_guide.dart';
import 'package:health_app/screens/widgets/waveform_card.dart';
import 'package:health_app/screens/widgets/zone_chip.dart';
import 'package:sizer/sizer.dart';

String _rectStr(Rect? r) => r == null
    ? 'null'
    : 'L:${r.left.toStringAsFixed(2)} T:${r.top.toStringAsFixed(2)} '
          'R:${r.right.toStringAsFixed(2)} B:${r.bottom.toStringAsFixed(2)}';

// ROI helpers
class _Roi {
  final int left, top, width, height;
  final Rect displayRect;
  const _Roi(
    this.left,
    this.top,
    this.width,
    this.height, {
    required this.displayRect,
  });
  bool get valid => width >= 4 && height >= 4;
}

Offset _toRaw(FaceMeshPoint p, CameraImage image) {
  if (Platform.isIOS) {
    return Offset(
      (image.width - 1 - p.x).clamp(0, image.width - 1).toDouble(),
      p.y.clamp(0, image.height - 1).toDouble(),
    );
  }
  return Offset(
    p.y.clamp(0, image.width - 1).toDouble(),
    (image.height - 1 - p.x).clamp(0, image.height - 1).toDouble(),
  );
}

Offset _toDisplay(FaceMeshPoint p, CameraImage image) {
  if (Platform.isIOS) {
    return Offset(
      1.0 - (p.x / image.width).clamp(0.0, 1.0),
      (p.y / image.height).clamp(0.0, 1.0),
    );
  }
  return Offset(
    1.0 - (p.x / image.height).clamp(0.0, 1.0),
    (p.y / image.width).clamp(0.0, 1.0),
  );
}

_Roi _roiFromIds(List<FaceMeshPoint> pts, List<int> ids, CameraImage img) {
  double mnX = double.infinity, mnY = double.infinity, mxX = 0, mxY = 0;
  double dnX = double.infinity, dnY = double.infinity, dxX = 0, dxY = 0;
  for (final id in ids) {
    if (id >= pts.length) continue;
    final raw = _toRaw(pts[id], img);
    final disp = _toDisplay(pts[id], img);
    if (raw.dx < mnX) mnX = raw.dx;
    if (raw.dy < mnY) mnY = raw.dy;
    if (raw.dx > mxX) mxX = raw.dx;
    if (raw.dy > mxY) mxY = raw.dy;
    if (disp.dx < dnX) dnX = disp.dx;
    if (disp.dy < dnY) dnY = disp.dy;
    if (disp.dx > dxX) dxX = disp.dx;
    if (disp.dy > dxY) dxY = disp.dy;
  }
  const pad = 0.015;
  final displayRect = Rect.fromLTRB(
    (dnX - pad).clamp(0.0, 1.0),
    (dnY - pad).clamp(0.0, 1.0),
    (dxX + pad).clamp(0.0, 1.0),
    (dxY + pad).clamp(0.0, 1.0),
  );

  if (mnX == double.infinity || mnY == double.infinity) {
    return _Roi(0, 0, 0, 0, displayRect: Rect.zero);
  }
  return _Roi(
    mnX.toInt().clamp(0, img.width - 1),
    mnY.toInt().clamp(0, img.height - 1),
    (mxX - mnX).toInt().clamp(0, img.width - mnX.toInt()),
    (mxY - mnY).toInt().clamp(0, img.height - mnY.toInt()),
    displayRect: displayRect,
  );
}

const _foreheadIds = [
  10,
  21,
  54,
  67,
  69,
  103,
  104,
  108,
  109,
  151,
  284,
  297,
  299,
  332,
  337,
  338,
  251,
];
const _leftCheekIds = [36, 50, 101, 119, 123, 187, 203, 206, 207, 216];
const _rightCheekIds = [266, 280, 330, 346, 347, 352, 411, 423, 426, 427, 436];

class FaceDetectScreen extends StatefulWidget {
  const FaceDetectScreen({Key? key}) : super(key: key);
  @override
  State<FaceDetectScreen> createState() => _FaceDetectScreenState();
}

class _FaceDetectScreenState extends State<FaceDetectScreen>
    with TickerProviderStateMixin {
  // Camera
  CameraController? _camera;
  bool _cameraReady = false;

  // Face mesh
  final FaceMeshDetector _meshDetector = FaceMeshDetector(
    option: FaceMeshDetectorOptions.faceMesh,
  );
  bool _meshBusy = false;
  List<FaceMeshPoint>? _prevPoints;
  FaceRois? _faceRois;
  // Scan state
  bool _isScanning = false;
  int _frameIndex = 0;
  double _progress = 0.0;
  int _motionFrames = 0;
  bool _isMotionActive = false;
  Rect? _lastFaceRect; // last known ROI from FaceMesh
  final List<double> ppgSignal = [];
  DateTime? _scanStartTime;
  bool _modelBusy = false; // separate lock for model
  // Frame buffer
  final List<FrameSample> _frameBuffer = [];
  final List<DateTime> _ppgTimestamps = [];
  //for warmup
  bool _isWarmedUp = false;
  static const int _warmupFramesNeeded = 30;   // faster start
  static const int _maxCameraFrames = 600;     // ~20 sec max
  static const int _targetSamples = 180;       // smaller buffer

// DO NOT hardcode effective FPS anymore
  double _currentFps = 30.0;

  // ── CRITICAL FPS — must match camera (30fps) even though we skip 2/3 frames.
  // Explanation: _frameIndex % 3 == 0 means we call processFrame() on every
  // 3rd camera frame — but the frames passed to TscanRunner are still taken
  // from 30fps video.  The model's temporal convolutions expect 33ms spacing.
  // If you set this to 10.0, BPM estimates will be off by 3×.

  static const double _effectiveFps = 10.0; //TscanRunner.effectiveFps; // 30.0

  // Results
  RppgResult? _result;
  double? _liveBpm;
  String _statusMsg = 'Position your face in the circle';
  String _debugMsg = '';

  // Animations
  late AnimationController _ringCtrl,
      _heartCtrl,
      _resultCtrl,
      _waveCtrl,
      _sweepCtrl;
  late Animation<double> _ringAnim, _heartScale, _resultAnim, _sweepAnim;

  @override
  void initState() {
    super.initState();
    TscanRunner.init().then(
      (_) => debugPrint('🟢 TscanRunner loaded: ${TscanRunner.isLoaded}'),
    );
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

    _ringCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _ringAnim = Tween<double>(
      begin: 0.97,
      end: 1.03,
    ).animate(CurvedAnimation(parent: _ringCtrl, curve: Curves.easeInOut));

    _heartCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _heartScale = Tween<double>(
      begin: 1.0,
      end: 1.4,
    ).animate(CurvedAnimation(parent: _heartCtrl, curve: Curves.easeOut));

    _resultCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _resultAnim = CurvedAnimation(
      parent: _resultCtrl,
      curve: Curves.elasticOut,
    );

    _waveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();

    _sweepCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();
    _sweepAnim = Tween<double>(begin: 0.0, end: 1.0).animate(_sweepCtrl);

    _initCamera();
  }

  // ── Camera init
  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      final front = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      final ctrl = CameraController(
        front,
        fps: 30,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: Platform.isIOS
            ? ImageFormatGroup.bgra8888
            : ImageFormatGroup.nv21,
      );
      await ctrl.initialize();
      try {
        await ctrl.setFlashMode(FlashMode.off);
        // await ctrl.setExposureMode(ExposureMode.locked);
        // await ctrl.setFocusMode(FocusMode.locked);
        // await ctrl.setFlashMode(FlashMode.off);
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _camera = ctrl;
        _cameraReady = true;
      });
    } catch (e) {
      if (mounted) setState(() => _statusMsg = 'Camera error: $e');
    }
  }

  Future<void> _startScan() async {
    if (!_cameraReady || _isScanning) return;
    _frameBuffer.clear();
    _prevPoints = null;
    _lastFaceRect = null;
    ppgSignal.clear();
    _scanStartTime = DateTime.now();
    _ppgTimestamps.clear();
    _isWarmedUp = false; //  RESET warmup state

    setState(() {
      _isScanning = true;
      _progress = 0;
      _result = null;
      _liveBpm = null;
      _frameIndex = 0;
      _motionFrames = 0;
      _statusMsg = 'Hold still…';
      _debugMsg = '';
    });
    _resultCtrl.reset();
    //  START STREAM FIRST
    await _camera!.startImageStream(_onFrame);
    // LET CAMERA STABILIZE
    await Future.delayed(const Duration(seconds: 2));
    //  NOW LOCK EVERYTHING
    try {
      await _camera!.setExposureMode(ExposureMode.auto);
      debugPrint("📸 Exposure LOCK ");
      // wait for auto-adjust
      await Future.delayed(const Duration(milliseconds: 1500));

      // NOW lock
      await _camera!.setExposureMode(ExposureMode.locked);
      debugPrint("📸 Exposure LOCK requested");
      await _camera!.setFocusMode(FocusMode.locked);
      // Optional tuning
      await _camera!.setExposureOffset(0.0);
      debugPrint("🔒 Camera locked (Exposure + Focus + WB)");
    } catch (e) {
      debugPrint("Lock error: $e");
    }
    // try {
    //   await _camera!.setExposureMode(ExposureMode.locked);
    // } catch (_) {}
    // await _camera!.startImageStream(_onFrame);
  }

  Future<void> _stopScan({bool doCompute = false}) async {
    if (!_isScanning) {
      debugPrint('[STOP] Already stopped — returning');
      return;
    }

    _isScanning = false;

    await _camera?.stopImageStream();

    try {
      await _camera!.setExposureMode(ExposureMode.auto);
    } catch (_) {}

    // ❌ Not enough data
    if (!doCompute || ppgSignal.length < 20) {
      setState(() {
        _statusMsg = ppgSignal.length < 20
            ? 'Not enough signal — keep face in circle'
            : 'Cancelled';
      });
      return;
    }

    debugPrint('🔵 RAW ppg:${ppgSignal.length} frames:${_frameBuffer.length}');

    if (mounted) {
      setState(() => _statusMsg = 'Computing BPM…');
    }

    await Future.delayed(const Duration(milliseconds: 16));

    // ✅ STEP 1: Clean signal (remove NaN / infinite)
    final cleanSignal = ppgSignal.where((v) => v.isFinite).toList();

    debugPrint(
        '📐 [CLEAN] kept ${cleanSignal.length}/${ppgSignal.length} samples');

    if (cleanSignal.length < 20) {
      if (mounted) {
        setState(() => _statusMsg = 'Signal too noisy — retry');
      }
      return;
    }

    // ✅ STEP 2: Calculate REAL FPS from timestamps
    double signalFps = 30.0;

    if (_ppgTimestamps.length >= 2) {
      final ms = _ppgTimestamps.last
          .difference(_ppgTimestamps.first)
          .inMilliseconds;

      signalFps = (_ppgTimestamps.length - 1) / (ms / 1000.0);
      signalFps = signalFps.clamp(8.0, 35.0);

      debugPrint('📐 [FPS] ${signalFps.toStringAsFixed(2)} Hz');
    }

    // Debug info
    debugPrint(
      '📐 [INFO] duration: ${(cleanSignal.length / signalFps).toStringAsFixed(1)}s '
          'samples:${cleanSignal.length}',
    );

    // ✅ STEP 3: NORMALIZE SIGNAL (CRITICAL FIX)
    final mean =
        cleanSignal.reduce((a, b) => a + b) / cleanSignal.length;

    final std = sqrt(
      cleanSignal
          .map((v) => pow(v - mean, 2))
          .reduce((a, b) => a + b) /
          cleanSignal.length,
    );

    final normalizedSignal =
    cleanSignal.map((v) => (v - mean) / (std + 1e-6)).toList();

    debugPrint(
      '📐 [NORMALIZED] first10: ${normalizedSignal.take(10).map((v) => v.toStringAsFixed(3)).join(", ")}',
    );

    // ✅ STEP 4: Process in isolate
    final output = await processSignalInIsolate(
      SignalProcessingInput(normalizedSignal, signalFps),
    );

    if (!mounted) return;

    // ✅ STEP 5: Update UI
    setState(() {
      _result = RppgResult(
        bpm: output.bpm,
        quality: output.quality,
        wave: output.wave,
        hrv: output.hrv,
        respiratoryRate: output.respiratoryRate,
      );

      _statusMsg = 'Done';

      _debugMsg =
      'BPM:${output.bpm.toStringAsFixed(1)} '
          'HRV:${output.hrv.toStringAsFixed(1)}ms '
          'SQI:${output.quality.toStringAsFixed(2)} '
          'fps:${signalFps.toStringAsFixed(1)} '
          'samples:${cleanSignal.length}';
    });

    // Animations
    _resultCtrl.forward();
    _heartCtrl.forward().then((_) => _heartCtrl.reverse());

    // ✅ Final debug
    debugPrint(
      '✅ [RESULT] '
          'BPM:${output.bpm.toStringAsFixed(1)}  '
          'HRV:${output.hrv.toStringAsFixed(1)}ms  '
          'SQI:${output.quality.toStringAsFixed(3)}  '
          'samples:${cleanSignal.length}  '
          'fps:${signalFps.toStringAsFixed(2)}',
    );
  }

  void _onFrame(CameraImage image) {
    if (!_isScanning) {
      return;
    }
    _frameIndex++;

    if (_modelBusy || _meshBusy) return;
    // print('_frameIndex $_frameIndex');

    // ✅ STOP at maximum frame count
    if (_frameIndex >= _maxCameraFrames) {
      debugPrint('🏁 [LIMIT] Reached $_frameIndex frames - stopping scan');
      _stopScan(doCompute: ppgSignal.length >= 30);
      return;
    }

    if (_frameIndex % 30 == 0) {
      debugPrint(
        '📸 [FRAME] #$_frameIndex/$_maxCameraFrames  '
        'warmup:${_isWarmedUp ? "✅" : "⏳${_frameBuffer.length}/20"}  '
        'meshBusy:$_meshBusy  modelBusy:$_modelBusy  '
        'hasROI:${_lastFaceRect != null}  ppg:${ppgSignal.length}',
      );
    }
    if (_frameIndex % 30 == 0 && !_meshBusy){
      _meshBusy = true;
      debugPrint('📦 ROI updated: ${_rectStr(_lastFaceRect)}');
      _updateFaceMesh(image).then((_) => _meshBusy = false).catchError((e) {
        debugPrint('❌ [MESH] Error: $e');
        _meshBusy = false;
        return null as dynamic;
      });
    }
    if (_lastFaceRect == null) return;
    // ✅ OPTIMIZED FRAME PROCESSING
    if (!_isWarmedUp) {
      if (_frameBuffer.length < _warmupFramesNeeded) {
        final frame = FaceFrameExtractor.extract(image, _lastFaceRect!);
        if (frame != null) {
          _frameBuffer.add(frame);
          debugPrint(
            '⏳ [WARMUP] Collecting: ${_frameBuffer.length}/$_warmupFramesNeeded',
          );
          if (_frameBuffer.length >= _warmupFramesNeeded) {
            _isWarmedUp = true;
            debugPrint(
              '✅ [WARMUP] Complete! Starting normal collection at frame $_frameIndex',
            );
          }
        } else {
          debugPrint('❌ [WARMUP] Frame extraction failed at $_frameIndex');
        }
      }
      return; // Never run model during warmup phase
    }

    // ── NORMAL MODE: every 3rd frame, skip if model busy ──
    if (_frameIndex % 5 != 0) return;
    // if (_frameIndex != 0) return;

    // if (_modelBusy) return;

    _modelBusy = true;
    _runModelOnFrame(image).then((_) => _modelBusy = false).catchError((e) {
      debugPrint('❌ [MODEL] Error: $e');
      _modelBusy = false;
      return null as dynamic;
    });
  }

  // FaceMesh — only updates ROI, runs ~1/s
  Future<void> _updateFaceMesh(CameraImage image) async {
    if (!_isScanning) return;

    final buf = WriteBuffer();
    for (final p in image.planes) buf.putUint8List(p.bytes);
    final inputImage = InputImage.fromBytes(
      bytes: buf.done().buffer.asUint8List(),
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: Platform.isIOS
            ? InputImageRotation.rotation0deg
            : InputImageRotation.rotation270deg,
        format: Platform.isIOS
            ? InputImageFormat.bgra8888
            : InputImageFormat.nv21,
        bytesPerRow: image.planes.first.bytesPerRow,
      ),
    );

    final meshes = await _meshDetector.processImage(inputImage);

    // if (!_isScanning || meshes.isEmpty) return;
    if (!_isScanning) return;
    if (meshes.isEmpty) {
      debugPrint('⚠️  [MESH] No face — skipping ROI update');
      return;
    }
    final points = meshes.first.points;
    // debugPrint('🧠 FaceMesh detected: ${points.length}');
    if (points.length < 460) return;

    // // Remove last N values that may have been collected during motion onset
    // if (ppgSignal.length > 5) {
    //   ppgSignal.removeRange(ppgSignal.length - 5, ppgSignal.length);
    //   debugPrint('🧹 Flushed 5 motion-corrupted samples from ppgSignal');
    // }
    bool isMotion = false;

    if (_prevPoints != null) {
      double total = 0;
      const refs = [1, 152, 234, 454];

      for (final id in refs) {
        if (id >= _prevPoints!.length || id >= points.length) continue;

        final dx = points[id].x - _prevPoints![id].x;
        final dy = points[id].y - _prevPoints![id].y;

        total += sqrt(dx * dx + dy * dy);
      }

      isMotion = (total / refs.length) > 3.5;
    }

    _prevPoints = points;

    if (isMotion) {
      debugPrint('⚠️ Motion detected — skipping frame');
      return;
    }
    final rawFore = _roiFromIds(points, _foreheadIds, image);
    const double foreheadShift = 0.08;

    final shiftedForeRect = Rect.fromLTRB(
      rawFore.displayRect.left,
      (rawFore.displayRect.top - foreheadShift).clamp(0.0, 1.0),
      rawFore.displayRect.right,
      rawFore.displayRect.bottom,
    );
    final height = shiftedForeRect.height;

    final trimmedForeRect = Rect.fromLTRB(
      shiftedForeRect.left,
      shiftedForeRect.top,
      shiftedForeRect.right,
      shiftedForeRect.top + height * 0.6, // 👈 only upper 60%
    );

    // Create final forehead ROI
    final roiFore = _Roi(
      rawFore.left,
      rawFore.top,
      rawFore.width,
      rawFore.height,
      displayRect: trimmedForeRect,
    );
    // Compute ROI
    // final roiFore = _roiFromIds(points, _foreheadIds, image);
    final roiRight = _roiFromIds(points, _rightCheekIds, image);
    final roiLeft = _roiFromIds(points, _leftCheekIds, image);

    if (!roiFore.valid) return;
    if (roiFore.displayRect.left.isNaN) return;

    final faceLeft = (roiFore.displayRect.left - 0.01).clamp(0.0, 1.0);
    final faceTop = (roiFore.displayRect.top - 0.01).clamp(0.0, 1.0);
    final faceRight = (roiFore.displayRect.right + 0.01).clamp(0.0, 1.0);
    final cheekBot = max(
      roiLeft.valid ? roiLeft.displayRect.bottom : roiFore.displayRect.bottom,
      roiRight.valid ? roiRight.displayRect.bottom : roiFore.displayRect.bottom,
    );

    final faceBottom = (cheekBot + 0.01).clamp(0.0, 1.0);
    if (faceRight <= faceLeft || faceBottom <= faceTop) return;

    _lastFaceRect = Rect.fromLTRB(faceLeft, faceTop, faceRight, faceBottom);
    debugPrint(
      '✅ [MESH] ROI set: L${faceLeft.toStringAsFixed(2)} T${faceTop.toStringAsFixed(2)} R${faceRight.toStringAsFixed(2)} B${faceBottom.toStringAsFixed(2)}',
    );

    if (mounted) {
      setState(() {
        _faceRois = FaceRois(
          forehead: roiFore.displayRect,
          leftCheek: roiLeft.valid ? roiLeft.displayRect : roiFore.displayRect,
          rightCheek: roiRight.valid
              ? roiRight.displayRect
              : roiFore.displayRect,
        );
        if (_statusMsg != 'Hold still…') _statusMsg = 'Hold still…';
      });
    }
  }

  // Model — runs at 10fps using cached ROI, NO FaceMesh wait
  Future<void> _runModelOnFrame(CameraImage image) async {
    if (!_isScanning) return;

    final faceRect = _lastFaceRect;
    if (faceRect == null) return;

    // 🟢 Quick safety check
    if (image.planes.isEmpty) return;

    // 🟢 Extract face ROI
    final frame = FaceFrameExtractor.extract(image, faceRect);
    if (frame == null) return;

    // 🟢 Skip bad lighting frames (huge stability boost)
    // if (frame.meanIntensity < 30 || frame.meanIntensity > 220) {
    //   return;
    // }

    // 🟢 Maintain smaller buffer (faster + lighter)
    _frameBuffer.add(frame);
    if (_frameBuffer.length > _targetSamples) {
      _frameBuffer.removeAt(0);
    }

    // 🟢 Ensure model is ready
    if (!TscanRunner.isLoaded) return;

    // 🟢 Run model only when enough frames collected
    if (_frameBuffer.length >= 20) {
      final window = _frameBuffer.sublist(_frameBuffer.length - 20);

      final result = TscanRunner.runOnFrames(window);

      if (result != null) {
        final val = result.last;

        // 🟢 Reject noisy spikes
        if (val.abs() < 1.5) {
          ppgSignal.add(val);
          _ppgTimestamps.add(DateTime.now());
        }

        // 🟢 EARLY STOP → fast scan (12–18 sec total)
        if (ppgSignal.length >= 150) {
          _stopScan(doCompute: true);
          return;
        }

        // 🟢 LIVE BPM (throttled → less lag)
        if (ppgSignal.length >= 80 && ppgSignal.length % 50 == 0) {
          double liveFps = _currentFps;

          if (_ppgTimestamps.length >= 2) {
            final ms = _ppgTimestamps.last
                .difference(_ppgTimestamps.first)
                .inMilliseconds;

            liveFps = (_ppgTimestamps.length - 1) / (ms / 1000.0);
            liveFps = liveFps.clamp(8.0, 35.0);
          }

          final tail = ppgSignal.length > 120 ? ppgSignal.length - 120 : 0;
          final slice = ppgSignal.sublist(tail);

          // 🟢 Normalize
          final mean = slice.reduce((a, b) => a + b) / slice.length;
          final std = sqrt(
            slice.map((v) => pow(v - mean, 2)).reduce((a, b) => a + b) /
                slice.length,
          );

          final normalized =
          slice.map((v) => (v - mean) / (std + 1e-6)).toList();

          // 🟢 Filter
          final filtered = butterworthBandpass(
            normalized,
            liveFps,
            lowHz: 0.8,
            highHz: 2.5,
          );

          // 🟢 Hybrid BPM calculation
          final spectralBpm = welchBpm(filtered, liveFps);
          final peaks = detectPeaksFixed(filtered, liveFps);
          final peakBpm = peakCountBpm(peaks, filtered.length, liveFps);

          int winSize = 32;
          while (winSize * 2 <= filtered.length) winSize *= 2;
          final numWindows =
              (filtered.length - winSize) ~/ (winSize ~/ 2) + 1;

          double bpm;
          if (numWindows >= 3 || peakBpm == 0) {
            bpm = spectralBpm;
          } else if ((spectralBpm - peakBpm).abs() > 10.0) {
            bpm = peakBpm;
          } else {
            bpm = spectralBpm;
          }

          bpm = bpm.clamp(40.0, 200.0);

          if (bpm > 40 && mounted) {
            setState(() => _liveBpm = bpm);

            // 🟢 Lightweight animation trigger
            _heartCtrl.forward().then((_) => _heartCtrl.reverse());
          }
        }
      }
    }

    // 🟢 PROGRESS (based on signal, not time → faster UX)
    final prog = (ppgSignal.length / 150).clamp(0.0, 1.0);

    // 🟢 Throttle UI updates (VERY IMPORTANT)
    if (_frameIndex % 10 == 0 && mounted) {
      setState(() {
        _progress = prog;

        if (kDebugMode) {
          _debugMsg =
          'ppg:${ppgSignal.length} frames:${_frameBuffer.length}';
        }
      });
    }
  }

  @override
  void dispose() {
    _isScanning = false; //  stops any in-flight frame processing
    _camera?.stopImageStream().catchError((_) {});
    _frameBuffer.clear();
    _camera?.dispose();
    _meshDetector.close();
    _ringCtrl.dispose();
    _heartCtrl.dispose();
    _resultCtrl.dispose();
    _waveCtrl.dispose();
    _sweepCtrl.dispose();
    TscanRunner.dispose();

    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sz = MediaQuery.of(context).size;
    final circleD = sz.width * 0.80;
    final dispBpm = _result?.bpm ?? _liveBpm;
    Color zColor = const Color(0xFF0AAAC3);
    String zLabel = '';
    if (dispBpm != null) {
      // final zone = getZone(dispBpm);
      // zColor = zone['color'];
      // zLabel = zone['label'];
    }

    return Scaffold(
      backgroundColor: const Color(0xFF060612),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              SizedBox(height: 2.h),

              // Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  children: [
                    const Text(
                      'Heart Rate Scan',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1D9E75).withOpacity(0.2),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: const Color(0xFF1D9E75),
                          width: 0.5.w,
                        ),
                      ),
                      child: Text(
                        'TSCAN',
                        style: TextStyle(
                          color: Color(0xFF1D9E75),
                          fontSize: 11.sp,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (dispBpm != null) ...[
                      SizedBox(width: 2.w),
                      ZoneChip(bpm: dispBpm.toString(), color: zColor),
                    ],
                  ],
                ),
              ),

              SizedBox(height: 3.h),
              Text(
                _statusMsg,
                style: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
              ),
              SizedBox(height: 5.h),

              // Camera circle
              Center(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    AnimatedBuilder(
                      animation: _ringAnim,
                      builder: (_, __) => Transform.scale(
                        scale: _isScanning ? _ringAnim.value : 1.0,
                        child: Container(
                          width: circleD + 32,
                          height: circleD + 32,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _isScanning
                                  ? zColor.withOpacity(0.45)
                                  : Colors.white.withOpacity(0.07),
                              width: 1.5.w,
                            ),
                            boxShadow: _isScanning
                                ? [
                                    BoxShadow(
                                      color: zColor.withOpacity(0.18),
                                      blurRadius: 36,
                                      spreadRadius: 4,
                                    ),
                                  ]
                                : [],
                          ),
                        ),
                      ),
                    ),
                    ClipOval(
                      child: SizedBox(
                        width: circleD,
                        height: circleD,
                        child: _cameraReady
                            // ? CameraPreview(_camera!)
                            ? FittedBox(
                                fit: BoxFit.cover,
                                child: SizedBox(
                                  width: _camera!.value.previewSize!.height,
                                  height: _camera!.value.previewSize!.width,
                                  child: Transform.rotate(
                                    angle: 0,
                                    // angle: 0 * 3.1415926535 / 180,
                                    child: CameraPreview(_camera!),
                                  ),
                                ),
                              )
                            : Container(
                                color: const Color(0xFF0F0F1E),
                                child: const Center(
                                  child: CircularProgressIndicator(
                                    color: Color(0xFF22D3EE),
                                    strokeWidth: 2,
                                  ),
                                ),
                              ),
                      ),
                    ),
                    if (_cameraReady)
                      SizedBox(
                        width: circleD,
                        height: circleD,
                        child: AnimatedBuilder(
                          animation: _sweepAnim,
                          builder: (_, __) => CustomPaint(
                            painter: FaceMeshOverlay(
                              rois: _faceRois,
                              isScanning: _isScanning,
                              color: zColor,
                              scanProgress: _sweepAnim.value,
                            ),
                          ),
                        ),
                      ),
                    if (_isScanning && _liveBpm != null)
                      Positioned(
                        bottom: circleD * 0.10,
                        child: LiveBpmPill(
                          bpm: _liveBpm!,
                          color: zColor,
                          heartAnim: _heartScale,
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(height: 4.h),

              // Progress bar
              Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _isScanning ? 'Collecting frames…' : '',
                        style: const TextStyle(
                          color: Color(0xFF475569),
                          fontSize: 11,
                        ),
                      ),
                      Text(
                        '${(_progress * 100).toInt()}%',
                        style: const TextStyle(
                          color: Color(0xFF475569),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 2.h),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: _isScanning ? _progress : 0,
                      minHeight: 6,
                      backgroundColor: Colors.white.withOpacity(0.06),
                      valueColor: AlwaysStoppedAnimation(
                        _isScanning ? zColor : const Color(0xFF22D3EE),
                      ),
                    ),
                  ),
                ],
              ),

              SizedBox(height: 3.h),
              if (kDebugMode && _frameBuffer.isNotEmpty)
                TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          FrameDebugScreen(frames: List.of(_frameBuffer)),
                    ),
                  ),
                  child: const Text(
                    'View Captured Frames',
                    style: TextStyle(color: Color(0xFF22D3EE), fontSize: 12),
                  ),
                ),
              //  Results
              if (_result != null)
                ScaleTransition(
                  scale: _resultAnim,
                  child: ResultCard(
                    result: _result!,
                    sampleCount: _frameBuffer.length,
                    heartAnim: _heartScale,
                    color: zColor,
                  ),
                ),

              // Respiratory rate badge
              if (_result != null && _result!.respiratoryRate > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                  child: _RespiratoryRateCard(rate: _result!.respiratoryRate),
                ),

              if (_result != null && _result!.wave.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                  child: WaveformCard(
                    wave: _result!.wave,
                    color: zColor,
                    ctrl: _waveCtrl,
                  ),
                ),

              if (_result != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
                  child: QualityBar(quality: _result!.quality),
                ),

              if (kDebugMode && _debugMsg.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: Text(
                    _debugMsg,
                    style: const TextStyle(color: Colors.amber, fontSize: 8),
                    textAlign: TextAlign.center,
                  ),
                ),

              ElevatedButton(
                onPressed: () {
                  runSignalValidationTests();
                },
                child: Text("Run Signal Test"),
              ),
              SizedBox(height: 2.h),
              // Start/Stop button
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 6,
                ),
                child: SizedBox(
                  width: double.infinity,
                  height: 5.h,
                  child: ElevatedButton(
                    onPressed: _cameraReady
                        ? (_isScanning
                              ? () => _stopScan(doCompute: false)
                              : _startScan)
                        : _stopScan,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isScanning
                          ? const Color(0xFF1E293B)
                          : zColor,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: _isScanning ? 0 : 6,
                      shadowColor: zColor.withOpacity(0.4),
                    ),
                    child: Text(
                      _isScanning
                          ? 'Cancel'
                          : (_result != null ? 'Scan Again' : 'Start Scan'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(height: 6.h),
            ],
          ),
        ),
      ),
    );
  }
}

class _RespiratoryRateCard extends StatelessWidget {
  final double rate;
  const _RespiratoryRateCard({required this.rate});

  String get _label {
    if (rate < 12) return 'Low';
    if (rate <= 20) return 'Normal';
    return 'Elevated';
  }

  Color get _color {
    if (rate < 12) return const Color(0xFF38BDF8);
    if (rate <= 20) return const Color(0xFF4ADE80);
    return const Color(0xFFFBBF24);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF0F0F1E),
        borderRadius: BorderRadius.circular(2.w),
        border: Border.all(color: _color.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.air, color: _color, size: 20),
          SizedBox(width: 5.w),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Respiratory Rate',
                style: TextStyle(color: Color(0xFF64748B), fontSize: 11),
              ),
              Text(
                '${rate.toStringAsFixed(1)} brpm',
                style: TextStyle(
                  color: _color,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: _color.withOpacity(0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              _label,
              style: TextStyle(
                color: _color,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

