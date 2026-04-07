// DATA MODELS  (Step 4 output / Step 5 input)

import 'dart:ui';

/// Average RGB of one ROI in one frame
class RgbSample {
  final double r, g, b;
  final DateTime timestamp;
  const RgbSample(this.r, this.g, this.b, this.timestamp);
}
/// Three parallel signals sent to the processing isolate.
/// fps = effective sample rate after frame-skip (typically 10 fps).
///
/// When you add TFLite:
///   input tensor shape → [1, N, 9]
///   where N = sample count, 9 = [fR,fG,fB, lcR,lcG,lcB, rcR,rcG,rcB]

class FaceRois {
  final Rect forehead;
  final Rect leftCheek;
  final Rect rightCheek;
  const FaceRois({
    required this.forehead,
    required this.leftCheek,
    required this.rightCheek,
  });
}

// Result model
class RppgResult {
  final double bpm;
  final double quality;
  final List<double> wave;
  final String source;
  final double hrv; // RMSSD ms
  final double respiratoryRate; // breaths/min (from signal envelope)

  const RppgResult({
    required this.bpm,
    required this.quality,
    required this.wave,
    this.source = 'tscan_tflite',
    this.hrv = 0.0,
    this.respiratoryRate = 0.0,
  });
}






// import 'dart:math';

// import 'package:flutter/foundation.dart';
// import 'package:health_app/screens/model/rppg_model.dart';


// class SignalProcessingInput {
//   final List<double> signal;
//   final double fps;
  
//   SignalProcessingInput(this.signal, this.fps);
// }

// class SignalProcessingOutput {
//   final double bpm;
//   final double quality;
//   final List<double> wave;
//   final double hrv;
//   final double respiratoryRate;
//   final int peakCount;
  
//   SignalProcessingOutput({
//     required this.bpm,
//     required this.quality,
//     required this.wave,
//     required this.hrv,
//     required this.respiratoryRate,
//     required this.peakCount,
//   });
// }


// // This function runs in a separate isolate
// Future<SignalProcessingOutput> processSignalInIsolate(SignalProcessingInput input) async {
//   return compute(_processSignal, input);
// }

// // Pure function that can run in isolate
// SignalProcessingOutput _processSignal(SignalProcessingInput input) {
//   final cleanSignal = input.signal.where((v) => v.isFinite).toList();
  
//   if (cleanSignal.length < 20) {
//     return SignalProcessingOutput(
//       bpm: 0,
//       quality: 0,
//       wave: [],
//       hrv: 0,
//       respiratoryRate: 0,
//       peakCount: 0,
//     );
//   }
  
//   // Center signal
//   final mean = cleanSignal.reduce((a, b) => a + b) / cleanSignal.length;
//   final centered = cleanSignal.map((v) => v - mean).toList();
  
//   // Filter
//   final filtered = butterworthBandpass(
//     centered,
//     input.fps,
//     lowHz: 0.7,
//     highHz: 3.5,
//   );
  
//   final mn = filtered.reduce(min);
//   final mx = filtered.reduce(max);
//   final range = mx - mn;
  
//   if (range < 1e-6) {
//     return SignalProcessingOutput(
//       bpm: 0,
//       quality: 0,
//       wave: [],
//       hrv: 0,
//       respiratoryRate: 0,
//       peakCount: 0,
//     );
//   }
  
//   // Compute metrics
//   final quality = signalQualityIndex(filtered, input.fps);
//   final rawBpm = welchBpm(filtered, input.fps);
//   final bpm = rawBpm.clamp(40.0, 200.0);
//   final wave = filtered.map((v) => (v - mn) / range).toList();
//   final peaks = detectPeaksFixed(filtered, input.fps);
//   // final hrv = computeRMSSD(peaks, input.fps);
//   final hrv = (quality >= 0.3 && peaks.length >= 4)
//     ? computeRMSSD(peaks, input.fps)
//     : 0.0;
//   final respRate = estimateRespiratoryRate(filtered, input.fps);
  
//   return SignalProcessingOutput(
//     bpm: bpm,
//     quality: quality,
//     wave: wave,
//     hrv: hrv,
//     respiratoryRate: respRate,
//     peakCount: peaks.length,
//   );
// }
// List<double> butterworthBandpass(
//   List<double> sig,
//   double fps, {
//   required double lowHz,
//   required double highHz,
// }) {
//     // debugPrint('📥 INPUT: ${sig.take(10).toList()}');

//   // Clamp highHz to safely below Nyquist
//   final nyq = fps / 2.0;
//   final safeHigh = (highHz).clamp(lowHz + 0.1, nyq * 0.95);

//   // Use normalized frequencies (0-1 where 1 = Nyquist)
//   final fl = lowHz / nyq; // normalized low
//   final fh = safeHigh / nyq; // normalized high

//   // Pre-warp for bilinear transform
//   final wl = tan(pi * fl / 2.0);
//   final wh = tan(pi * fh / 2.0);

//   if (wl <= 0 || wh <= wl) return sig; // safety guard

//   final bw = wh - wl;
//   final w0 = sqrt(wl * wh);

//   List<double> result = List<double>.from(sig);

//   for (int pass = 0; pass < 2; pass++) {
//     final q = w0 / bw;
//     final k = w0; // center frequency
//     final norm = 1.0 / (1.0 + k / q + k * k);
//     final b0 = bw * norm;
//     final b2 = -bw * norm;
//     final a1 = 2.0 * (k * k - 1.0) * norm;
//     final a2 = (1.0 - k / q + k * k) * norm;

//     final out = List<double>.filled(result.length, 0.0);
//     double x1 = 0, x2 = 0, y1 = 0, y2 = 0;
//     for (int i = 0; i < result.length; i++) {
//       out[i] = b0 * result[i] + b2 * x2 - a1 * y1 - a2 * y2;
//       x2 = x1;
//       x1 = result[i];
//       y2 = y1;
//       y1 = out[i];
//     }
//     result = out;
//       // debugPrint('🔄 PASS $pass (first 10): ${result.take(10).toList()}');

//   }
//   ///for debugging remove at end 
//   final minVal = result.reduce(min);
// final maxVal = result.reduce(max);

// // debugPrint(' OUTPUT (first 10): ${result.take(10).toList()}');
// // debugPrint(' RANGE: ${maxVal - minVal}');
//   return result;
// }

// double welchBpm(List<double> signal, double fps) {
//   // Adaptive window: largest power-of-2 ≤ signal length, min 32.
//   // Fixed window of 128 caused 42.2 BPM minimum-bin bug when signal < 256.
//   int wSz = 32;
//   while (wSz * 2 <= signal.length) wSz *= 2;

//   final halfW = wSz ~/ 2;
//   final numWin = (signal.length - wSz) ~/ halfW + 1;
//   if (numWin < 1) return simpleFftBpm(signal, fps);

//   final avgP = List<double>.filled(halfW, 0.0);
//   for (int w = 0; w < numWin; w++) {
//     final st = w * halfW;
//     final win = signal.sublist(st, st + wSz).toList();
//     for (int i = 0; i < wSz; i++) {
//       win[i] *= 0.5 * (1 - cos(2 * pi * i / (wSz - 1)));
//     }
//     for (int k = 0; k < halfW; k++) {
//       double re = 0, im = 0;
//       for (int i = 0; i < wSz; i++) {
//         final a = 2 * pi * k * i / wSz;
//         re += win[i] * cos(a);
//         im -= win[i] * sin(a);
//       }
//       avgP[k] += (re * re + im * im) / numWin;
//     }
//   }
//   final minK = (0.7 * wSz / fps).ceil().clamp(1, halfW - 1);
//   final maxK = (3.5 * wSz / fps).floor().clamp(minK, halfW - 1);
//   double maxP = 0;
//   int peak = minK;
//   for (int k = minK; k <= maxK; k++) {
//     if (avgP[k] > maxP) {
//       maxP = avgP[k];
//       peak = k;
//     }
//   }
//   print('fps123 $fps');
//   return peak * fps / wSz * 60.0;
// }

// double simpleFftBpm(List<double> signal, double fps) {
//   final n = signal.length;
//   final m = signal.reduce((a, b) => a + b) / n;
//   final s = signal.map((v) => v - m).toList();
//   double maxP = 0;
//   double peakHz = 1.2;
//   final minK = (0.7 * n / fps).ceil();
//   final maxK = (3.5 * n / fps).floor();
//   for (int k = minK; k <= maxK; k++) {
//     double re = 0, im = 0;
//     for (int i = 0; i < n; i++) {
//       final a = 2 * pi * k * i / n;
//       re += s[i] * cos(a);
//       im -= s[i] * sin(a);
//     }
//     final p = re * re + im * im;
//     if (p > maxP) {
//       maxP = p;
//       peakHz = k * fps / n;
//     }
//   }
//   return peakHz * 60.0;
// }

// // Z-score normalize (mean=0, std=1) — required before peak detection
// List<double> zscoreNormalize(List<double> signal) {
//   if (signal.length < 2) return signal;
//   final m = signal.reduce((a, b) => a + b) / signal.length;
//   final v =
//       signal.map((x) => (x - m) * (x - m)).reduce((a, b) => a + b) /
//       signal.length;
//   final std = sqrt(v);
//   if (std < 1e-9) return signal.map((_) => 0.0).toList();
//   return signal.map((x) => (x - m) / std).toList();
// }

// // Moving-average smoothing (window=7, as validated in Python)
// List<double> smoothSignal(List<double> signal, int window) {
//   final out = List<double>.filled(signal.length, 0.0);
//   final half = window ~/ 2;
//   for (int i = 0; i < signal.length; i++) {
//     final a = (i - half).clamp(0, signal.length - 1);
//     final b = (i + half).clamp(0, signal.length - 1);
//     double sum = 0;
//     for (int j = a; j <= b; j++) sum += signal[j];
//     out[i] = sum / (b - a + 1);
//   }
//   return out;
// }

// /// Respiratory rate from rPPG signal envelope via low-frequency FFT (0.1–0.5 Hz = 6–30 brpm)
// double estimateRespiratoryRate(List<double> signal, double fps) {
//   if (signal.length < 60) return 0.0;
//   final windowSize = (fps * 1.0).round().clamp(3, signal.length ~/ 4);
//   final envelope = signalEnvelope(signal, windowSize);
  
//   // Search 0.1–0.5 Hz only (6–30 brpm)
//   final n = envelope.length;
//   final m = envelope.reduce((a, b) => a + b) / n;
//   final s = envelope.map((v) => v - m).toList();
//   double maxP = 0;
//   double peakHz = 0.25;
//   final minK = (0.1 * n / fps).ceil().clamp(1, n ~/ 2 - 1);
//   final maxK = (0.5 * n / fps).floor().clamp(minK, n ~/ 2 - 1);
//   for (int k = minK; k <= maxK; k++) {
//     double re = 0, im = 0;
//     for (int i = 0; i < n; i++) {
//       final a = 2 * pi * k * i / n;
//       re += s[i] * cos(a);
//       im -= s[i] * sin(a);
//     }
//     final p = re * re + im * im;
//     if (p > maxP) { maxP = p; peakHz = k * fps / n; }
//   }
//   return (peakHz * 60.0).clamp(6.0, 30.0);
// }

// List<int> detectPeaksFixed(List<double> signal, double fps) {
//   final zs = zscoreNormalize(signal);
//   final smoothed = smoothSignal(zs, 7);
//   final minDist = (fps * 60.0 / 180.0).round().clamp(1, smoothed.length);
//   final mean = smoothed.reduce((a, b) => a + b) / smoothed.length;
//   final variance =
//       smoothed.map((v) => (v - mean) * (v - mean)).reduce((a, b) => a + b) /
//       smoothed.length;
//   final std = sqrt(variance);
//   final threshold = mean + 0.2 * std;

//   final peaks = <int>[];
//   int last = 0;
//   for (int i = 1; i < smoothed.length - 1; i++) {
//     if (smoothed[i] > smoothed[i - 1] &&
//         smoothed[i] > smoothed[i + 1] &&
//         smoothed[i] > threshold &&
//         i - last > minDist) {
//       peaks.add(i);
//       last = i;
//     }
//   }
//   return peaks;
// }

// /// RMSSD from inter-beat intervals (filtered 300–2000 ms)
// double computeRMSSD(List<int> peaks, double fps) {
//   if (peaks.length < 3) return 0.0;
//   final rr = <double>[];
//   for (int i = 1; i < peaks.length; i++) {
//     final ms = (peaks[i] - peaks[i - 1]) / fps * 1000.0;
//     if (ms > 300 && ms < 2000) rr.add(ms);
//   }
//   if (rr.length < 2) return 0.0;
//   double sumSq = 0;
//   for (int i = 1; i < rr.length; i++) {
//     final d = rr[i] - rr[i - 1];
//     sumSq += d * d;
//   }
//   return sqrt(sumSq / (rr.length - 1));
// }

// /// Simple amplitude envelope via abs + smoothing
// List<double> signalEnvelope(List<double> signal, int window) {
//   final abs = signal.map((v) => v.abs()).toList();
//   return smoothSignal(abs, window);
// }


// double signalQualityIndex(List<double> signal, double fps) {
//   if (signal.length < 30) return 0.0;
//   final n = signal.length;
//   final m = signal.reduce((a, b) => a + b) / n;
//   final c = signal.map((v) => v - m).toList();
//   final variance = c.map((v) => v * v).reduce((a, b) => a + b) / n;
//   if (variance < 1e-6) return 0.0;
//   double peak = 0, total = 0;
//   final minK = (0.7 * n / fps).ceil();
//   final maxK = (3.5 * n / fps).floor();
//   for (int k = 1; k < n ~/ 2; k++) {
//     double re = 0, im = 0;
//     for (int i = 0; i < n; i++) {
//       final a = 2 * pi * k * i / n;
//       re += c[i] * cos(a);
//       im -= c[i] * sin(a);
//     }
//     final p = re * re + im * im;
//     total += p;
//     if (k >= minK && k <= maxK && p > peak) peak = p;
//   }
//   if (total == 0) return 0.0;
//   return ((peak / total) / 0.3).clamp(0.0, 1.0);
// }

// void runSignalValidationTests() {
//   debugPrint('\n🧪 SIGNAL VALIDATION START\n');

//   const fps = 10.0;

//   // =========================
//   // TEST 1: Perfect HR
//   // =========================
//   {
//     final trueBpm = 72.0;
//     final hz = trueBpm / 60.0;

//     final signal = List.generate(
//       150,
//       (i) => sin(2 * pi * hz * i / fps),
//     );

//     final out = _processSignal(SignalProcessingInput(signal, fps));

//     debugPrint('✅ TEST 1: PERFECT SIGNAL');
//     debugPrint('Expected BPM: $trueBpm');
//     debugPrint('Got BPM     : ${out.bpm}');
//     debugPrint('HRV         : ${out.hrv} (should be ~0)');
//     debugPrint('Peaks       : ${out.peakCount}');
//     debugPrint('Quality     : ${out.quality}');
//     debugPrint('-----------------------------');
//   }

//   // =========================
//   // TEST 2: HRV SIGNAL
//   // =========================
//   {
//     final baseHz = 1.2; // 72 BPM

//     // Add slight frequency modulation (simulates HRV)
//     final signal = List.generate(150, (i) {
//       final t = i / fps;
//       final mod = 0.1 * sin(2 * pi * 0.1 * t); // slow variation
//       return sin(2 * pi * (baseHz + mod) * t);
//     });

//     final out = _processSignal(SignalProcessingInput(signal, fps));

//     debugPrint('🟡 TEST 2: HRV SIGNAL');
//     debugPrint('Expected BPM: ~72');
//     debugPrint('Got BPM     : ${out.bpm}');
//     debugPrint('HRV         : ${out.hrv} (should be >0)');
//     debugPrint('Peaks       : ${out.peakCount}');
//     debugPrint('-----------------------------');
//   }

//   // =========================
//   // TEST 3: NOISY SIGNAL
//   // =========================
//   {
//     final rng = Random(42);
//     final hz = 1.2;

//     final signal = List.generate(
//       150,
//       (i) =>
//           sin(2 * pi * hz * i / fps) +
//           (rng.nextDouble() - 0.5) * 0.4, // noise
//     );

//     final out = _processSignal(SignalProcessingInput(signal, fps));

//     debugPrint('🔴 TEST 3: NOISY SIGNAL');
//     debugPrint('Expected BPM: ~72');
//     debugPrint('Got BPM     : ${out.bpm}');
//     debugPrint('HRV         : ${out.hrv}');
//     debugPrint('Quality     : ${out.quality}');
//     debugPrint('-----------------------------');
//   }

//   debugPrint('\n🧪 TEST COMPLETE\n');
// }



// // Signal processing  (all validated against Python test suite)
// // Butterworth-style 2-pass bandpass filter
// // INPUT  → noisy signal
// // FILTER → keep only 0.7–3.5 Hz
// // OUTPUT → clean pulse signal

// // List<double> _butterworthBandpass(
// //   List<double> sig,
// //   double fps, {
// //   required double lowHz,
// //   required double highHz,
// // }) {
// //   //Maximum frequency your signal can represent
// //   final nyq = fps / 2.0;
// //
// //   final wl = 2 * tan(pi * lowHz / nyq);
// //   final wh = 2 * tan(pi * highHz / nyq);
// //   final bw = wh - wl;
// //   final w0 = sqrt(wl * wh);
// //   List<double> result = List<double>.from(sig);
// //   for (int pass = 0; pass < 2; pass++) {
// //     final q = w0 / bw;
// //     final k = tan(pi * w0 / 2);
// //     final norm = 1 / (1 + k / q + k * k);
// //     final b0 = bw * norm;
// //     final b2 = -bw * norm;
// //     final a1 = 2 * (k * k - 1) * norm;
// //     final a2 = (1 - k / q + k * k) * norm;
// //     final out = List<double>.filled(result.length, 0.0);
// //     double x1 = 0, x2 = 0, y1 = 0, y2 = 0;
// //     for (int i = 0; i < result.length; i++) {
// //       out[i] = b0 * result[i] + b2 * x2 - a1 * y1 - a2 * y2;
// //       x2 = x1;
// //       x1 = result[i];
// //       y2 = y1;
// //       y1 = out[i];
// //     }
// //     result = out;
// //   }
// //   return result;
// // }
// /// Peak detector validated in Python:
// ///   - z-score first
// ///   - smooth window=7
// ///   - minDist = fps * 60 / 180  (matches 180 BPM max)
// ///   - threshold = mean + 0.2 * std  (on smoothed signal
// //
// // /// Welch PSD → peak BPM
// // double _welchBpm(List<double> signal, double fps) {
// //   const wSz = 128, overlap = 64;
// //   // ADD THIS CHECK — fall back to simple FFT if signal too short for Welch
// //   if (signal.length < wSz) return _simpleFftBpm(signal, fps);
// //   final numWin = (signal.length - wSz) ~/ (wSz - overlap) + 1;
// //   if (numWin < 1) return _simpleFftBpm(signal, fps);
// //
// //   final avgP = List<double>.filled(wSz ~/ 2, 0.0);
// //   for (int w = 0; w < numWin; w++) {
// //     final st = w * (wSz - overlap);
// //     final win = signal.sublist(st, st + wSz).toList();
// //     for (int i = 0; i < wSz; i++) {
// //       win[i] *= 0.5 * (1 - cos(2 * pi * i / (wSz - 1)));
// //     }
// //     for (int k = 0; k < wSz ~/ 2; k++) {
// //       double re = 0, im = 0;
// //       for (int i = 0; i < wSz; i++) {
// //         final a = 2 * pi * k * i / wSz;
// //         re += win[i] * cos(a);
// //         im -= win[i] * sin(a);
// //       }
// //       avgP[k] += (re * re + im * im) / numWin;
// //     }
// //   }
// //   final minK = (0.7 * wSz / fps).ceil();
// //   final maxK = (3.5 * wSz / fps).floor().clamp(0, avgP.length - 1);
// //   double maxP = 0;
// //   int peak = minK;
// //   for (int k = minK; k <= maxK; k++) {
// //     if (avgP[k] > maxP) {
// //       maxP = avgP[k];
// //       peak = k;
// //     }
// //   }
// //   return peak * fps / wSz * 60.0;
// // }


