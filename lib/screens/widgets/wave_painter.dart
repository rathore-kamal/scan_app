import 'package:flutter/material.dart';

class WavePainter extends CustomPainter {
  final List<double> wave;
  final Color color;
  WavePainter(this.wave, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    if (wave.length < 2) return;
    final glow = Paint()
      ..color = color.withOpacity(0.2)
      ..strokeWidth = 8
      ..style = PaintingStyle.stroke
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    final line = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final count = wave.length.clamp(2, 150);
    final start = wave.length - count;
    final path = Path();
    final gp = Path();
    for (int i = 0; i < count; i++) {
      final x = (i / (count - 1)) * size.width;
      final y =
          size.height - wave[start + i] * size.height * 0.8 - size.height * 0.1;
      if (i == 0) {
        path.moveTo(x, y);
        gp.moveTo(x, y);
      } else {
        path.lineTo(x, y);
        gp.lineTo(x, y);
      }
    }
    canvas.drawPath(gp, glow);
    canvas.drawPath(path, line);
  }

  @override
  bool shouldRepaint(WavePainter o) => o.wave != wave;
}
