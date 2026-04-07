import 'package:flutter/material.dart';
import 'package:sizer/sizer.dart';

class LiveBpmPill extends StatelessWidget {
  final double bpm;
  final Color color;
  final Animation<double> heartAnim;
  const LiveBpmPill({
    required this.bpm,
    required this.color,
    required this.heartAnim,
  });
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
    decoration: BoxDecoration(
      color: Colors.black.withOpacity(0.30),
      borderRadius: BorderRadius.circular(30),
      border: Border.all(color: color.withOpacity(0.5), width: 3),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: heartAnim,
          builder: (_, child) =>
              Transform.scale(scale: heartAnim.value, child: child!),
          child: Icon(Icons.favorite, color: color, size: 11.sp),
        ),
        SizedBox(width: 2.w),
        Text(
          '~${bpm.round()} BPM',
          style: TextStyle(
            color: color,
            fontSize: 12.sp,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}
