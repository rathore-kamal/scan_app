import 'package:flutter/material.dart';
import 'package:health_app/screens/video_ml/facemeshpainter.dart';
import 'package:sizer/sizer.dart';

class ZoneChip extends StatelessWidget {
  final String bpm;
  final Color color;

  const ZoneChip({required this.bpm, required this.color});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
    decoration: BoxDecoration(
      color: color.withOpacity(0.12),
      borderRadius: BorderRadius.circular(1.5.w),
      border: Border.all(color: color.withOpacity(0.10), width: 0.6.w),
    ),
    child: Text(
      bpm,
      style: TextStyle(
        color: color,
        fontSize: 10.sp,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
