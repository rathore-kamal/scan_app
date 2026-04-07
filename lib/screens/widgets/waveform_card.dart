import 'package:flutter/material.dart';
import 'package:health_app/screens/widgets/wave_painter.dart';
import 'package:sizer/sizer.dart';

class WaveformCard extends StatelessWidget {
  final List<double> wave;
  final Color color;
  final AnimationController ctrl;

  const WaveformCard({
    required this.wave,
    required this.color,
    required this.ctrl,
  });

  @override
  Widget build(BuildContext context) {
    final width = 100.w;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 1.5.h),
      decoration: BoxDecoration(
        color: const Color(0xFF0D1117),
        borderRadius: BorderRadius.circular(16), // ✅ fixed
        border: Border.all(
          color: color.withOpacity(0.4),
          width: 0.4.w, // ✅ fixed thin border
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          /// HEADER
          Row(
            children: [
              Text(
                'Pulse Waveform',
                style: TextStyle(
                  color: const Color(0xFF94A3B8),
                  fontSize: 11.sp,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Spacer(),

              /// Dot indicator
              Container(
                width: 1.5.w, // ✅ fixed (important)
                height: 1.5.h,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),

              SizedBox(width: 1.w),

              Text(
                'rPPG',
                style: TextStyle(
                  color: color,
                  fontSize: 11.sp,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),

          SizedBox(height: 2.h), // ✅ reduced gap
          /// WAVEFORM
          AnimatedBuilder(
            animation: ctrl,
            builder: (_, __) => SizedBox(
              height: 5.h, //stable height
              width: double.infinity,
              child: CustomPaint(painter: WavePainter(wave, color)),
            ),
          ),
        ],
      ),
    );
  }
}
