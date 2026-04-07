import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:health_app/screens/model/tscan_runner.dart';
import 'package:sizer/sizer.dart';

class FrameDebugScreen extends StatefulWidget {
  final List<FrameSample> frames;
  const FrameDebugScreen({Key? key, required this.frames}) : super(key: key);

  @override
  State<FrameDebugScreen> createState() => _FrameDebugScreenState();
}

class _FrameDebugScreenState extends State<FrameDebugScreen> {
  // Converted images for display
  final List<ui.Image?> _images = [null, null, null];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _convertFrames();
  }

  /// Convert Float32List (72x72x3, 0-1) → ui.Image for display
  Future<ui.Image> _float32ToImage(Float32List pixels) async {
    const size = 72;
    // Build RGBA Uint8List from RGB Float32List
    final rgba = Uint8List(size * size * 4);
    for (int i = 0; i < size * size; i++) {
      rgba[i * 4] = (pixels[i * 3] * 255).clamp(0, 255).toInt(); // R
      rgba[i * 4 + 1] = (pixels[i * 3 + 1] * 255).clamp(0, 255).toInt(); // G
      rgba[i * 4 + 2] = (pixels[i * 3 + 2] * 255).clamp(0, 255).toInt(); // B
      rgba[i * 4 + 3] = 255; // A = fully opaque
    }

    // Decode into ui.Image
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      rgba,
      size,
      size,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }

  Future<void> _convertFrames() async {
    if (widget.frames.isEmpty) {
      setState(() => _loading = false);
      return;
    }

    // Pick 3 frames: first, middle, last
    final total = widget.frames.length;
    final picks = [0, total ~/ 2, total - 1];

    for (int i = 0; i < 3; i++) {
      final idx = picks[i].clamp(0, total - 1);
      try {
        final img = await _float32ToImage(widget.frames[idx].pixels);
        if (mounted) setState(() => _images[i] = img);
      } catch (e) {
        debugPrint('Frame convert error: $e');
      }
    }

    if (mounted) setState(() => _loading = false);
  }

  /// Compute simple stats from a frame
  Map<String, String> _frameStats(FrameSample frame) {
    final p = frame.pixels;
    double sumR = 0, sumG = 0, sumB = 0;
    double minV = 1, maxV = 0;
    const count = 72 * 72;

    for (int i = 0; i < count; i++) {
      sumR += p[i * 3];
      sumG += p[i * 3 + 1];
      sumB += p[i * 3 + 2];
      final v = p[i * 3 + 1]; // green channel
      if (v < minV) minV = v;
      if (v > maxV) maxV = v;
    }

    return {
      'Mean R': (sumR / count * 255).toStringAsFixed(1),
      'Mean G': (sumG / count * 255).toStringAsFixed(1),
      'Mean B': (sumB / count * 255).toStringAsFixed(1),
      'G range':
          '${(minV * 255).toStringAsFixed(1)}–${(maxV * 255).toStringAsFixed(1)}',
    };
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.frames.length;
    final labels = [
      'Frame 0 (first)',
      'Frame ${total ~/ 2} (middle)',
      'Frame ${total - 1} (last)',
    ];
    final picks = [0, total ~/ 2, total - 1];

    return Scaffold(
      backgroundColor: const Color(0xFF060612),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F0F1E),
        title: Text(
          'Captured Frames ($total total)',
          style: const TextStyle(color: Colors.white, fontSize: 16),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF22D3EE)),
            )
          : total == 0
          ? const Center(
              child: Text(
                'No frames captured',
                style: TextStyle(color: Colors.white54),
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Summary
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1D9E75).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFF1D9E75).withOpacity(0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.info_outline,
                          color: Color(0xFF1D9E75),
                          size: 18,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Each frame is 72×72 RGB (normalized 0–1)\n'
                            'Displayed at 4× scale for visibility',
                            style: const TextStyle(
                              color: ui.Color.fromARGB(255, 13, 21, 19),
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // 3 frames
                  for (int i = 0; i < 3; i++) ...[
                    _FrameCard(
                      label: labels[i],
                      image: _images[i],
                      stats: picks[i] < total
                          ? _frameStats(widget.frames[picks[i]])
                          : {},
                      frameIndex: picks[i],
                    ),
                    const SizedBox(height: 20),
                  ],

                  // Pixel value grid for first frame
                  if (total > 0) ...[
                    const Text(
                      'Raw pixel values — top-left 5×5 of frame 0 (R,G,B)',
                      style: TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                    const SizedBox(height: 8),
                    _PixelGrid(pixels: widget.frames[0].pixels),
                  ],
                ],
              ),
            ),
    );
  }
}

// ─── Frame display card ───────────────────────────────────────────────────────
class _FrameCard extends StatelessWidget {
  final String label;
  final ui.Image? image;
  final Map<String, String> stats;
  final int frameIndex;

  const _FrameCard({
    required this.label,
    required this.image,
    required this.stats,
    required this.frameIndex,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0F0F1E),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Image at 4× scale
              Container(
                width: 100, // 72 × 4
                height: 100,
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white24),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: image != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(7),
                        child: RawImage(
                          image: image,
                          width: 288,
                          height: 288,
                          filterQuality: FilterQuality.none, // show raw pixels
                        ),
                      )
                    : const Center(
                        child: CircularProgressIndicator(
                          color: Color(0xFF22D3EE),
                          strokeWidth: 2,
                        ),
                      ),
              ),

              SizedBox(width: 1.w),

              // Stats
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Channel means',
                      style: TextStyle(color: Colors.white38, fontSize: 10),
                    ),
                    const SizedBox(height: 6),
                    for (final e in stats.entries) ...[
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: e.key.startsWith('Mean R')
                                  ? Colors.red
                                  : e.key.startsWith('Mean G')
                                  ? Colors.green
                                  : e.key.startsWith('Mean B')
                                  ? Colors.blue
                                  : Colors.white38,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${e.key}: ${e.value}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                    ],
                    const SizedBox(height: 8),
                    const Text(
                      'Expected for face:',
                      style: TextStyle(color: Colors.white38, fontSize: 10),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'R: 150–220\nG: 100–170\nB: 80–140',
                      style: TextStyle(color: Colors.white38, fontSize: 10),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── 5×5 pixel value grid ─────────────────────────────────────────────────────
class _PixelGrid extends StatelessWidget {
  final Float32List pixels;
  const _PixelGrid({required this.pixels});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0F0F1E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        children: List.generate(5, (row) {
          return Row(
            children: List.generate(5, (col) {
              final idx = (row * 72 + col) * 3;
              final r = (pixels[idx] * 255).toInt();
              final g = (pixels[idx + 1] * 255).toInt();
              final b = (pixels[idx + 2] * 255).toInt();
              return Expanded(
                child: Container(
                  margin: const EdgeInsets.all(2),
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Color.fromRGBO(r, g, b, 1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '$r\n$g\n$b',
                    style: TextStyle(
                      color: g > 128 ? Colors.black54 : Colors.white54,
                      fontSize: 7,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }),
          );
        }),
      ),
    );
  }
}
