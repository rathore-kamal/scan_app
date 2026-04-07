import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:health_app/screens/model/rppg_model.dart';

class FaceMeshOverlay extends CustomPainter {
  final FaceRois? rois;
  final bool isScanning;
  final Color color;
  final double scanProgress;

  const FaceMeshOverlay({
    required this.rois,
    required this.isScanning,
    required this.color,
    required this.scanProgress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (rois == null) {
      // No face detected — show soft oval guide
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(size.width / 2, size.height * 0.45),
          width: size.width * 0.55,
          height: size.height * 0.65,
        ),
        Paint()
          ..color = Colors.white24
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      return;
    }
    _drawBox(canvas, size, rois!.forehead, 'FOREHEAD', true);
    _drawBox(canvas, size, rois!.leftCheek, 'L.CHEEK', false);
    _drawBox(canvas, size, rois!.rightCheek, 'R.CHEEK', false);
  }

  void _drawBox(
    Canvas canvas,
    Size size,
    Rect norm,
    String label,
    bool primary,
  ) {
    // Convert 0–1 normalised → actual pixels
    final rect = Rect.fromLTRB(
      norm.left * size.width,
      norm.top * size.height,
      norm.right * size.width,
      norm.bottom * size.height,
    );
    final paint = Paint()
      ..color = isScanning
          ? color.withOpacity(primary ? 1.0 : 0.6)
          : Colors.white38
      ..style = PaintingStyle.stroke
      ..strokeWidth = primary ? 2.2 : 1.6
      ..strokeCap = StrokeCap.round;

    _corners(canvas, rect, primary ? 12.0 : 9.0, paint);

    // Sweep line inside forehead box while scanning
    if (isScanning && primary) {
      final sweepY = rect.top + rect.height * scanProgress;
      if (sweepY > rect.top && sweepY < rect.bottom) {
        canvas.drawLine(
          Offset(rect.left + 4, sweepY),
          Offset(rect.right - 4, sweepY),
          Paint()
            ..shader = LinearGradient(
              colors: [
                Colors.transparent,
                color.withOpacity(0.5),
                Colors.transparent,
              ],
            ).createShader(rect)
            ..strokeWidth = 1.5
            ..style = PaintingStyle.stroke,
        );
      }
    }

    // Label
    if (isScanning) {
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: color.withOpacity(0.65),
            fontSize: 7,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(rect.center.dx - tp.width / 2, rect.bottom + 3));
    }
  }

  void _corners(Canvas canvas, Rect r, double s, Paint p) {
    canvas.drawLine(Offset(r.left, r.top + s), Offset(r.left, r.top), p);
    canvas.drawLine(Offset(r.left, r.top), Offset(r.left + s, r.top), p);
    canvas.drawLine(Offset(r.right - s, r.top), Offset(r.right, r.top), p);
    canvas.drawLine(Offset(r.right, r.top), Offset(r.right, r.top + s), p);
    canvas.drawLine(Offset(r.left, r.bottom - s), Offset(r.left, r.bottom), p);
    canvas.drawLine(Offset(r.left, r.bottom), Offset(r.left + s, r.bottom), p);
    canvas.drawLine(
      Offset(r.right - s, r.bottom),
      Offset(r.right, r.bottom),
      p,
    );
    canvas.drawLine(
      Offset(r.right, r.bottom),
      Offset(r.right, r.bottom - s),
      p,
    );
  }

  @override
  bool shouldRepaint(FaceMeshOverlay o) =>
      o.rois != rois ||
      o.isScanning != isScanning ||
      o.color != color ||
      o.scanProgress != scanProgress;
}
