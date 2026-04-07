import 'package:flutter/material.dart';
import 'package:health_app/screens/model/rppg_model.dart';
import 'package:health_app/screens/video_ml/facemeshpainter.dart';
import 'package:sizer/sizer.dart';

class ResultCard extends StatelessWidget {
  final RppgResult result;
  final int sampleCount;
  final Animation<double> heartAnim;
  final Color color;
  const ResultCard({
    required this.result,
    required this.sampleCount,
    required this.heartAnim,
    required this.color,
  });

  Color _zoneColor(double bpm) {
    if (bpm < 60) return const Color(0xFF38BDF8);
    if (bpm < 100) return const Color(0xFF4ADE80);
    if (bpm < 140) return const Color(0xFFFBBF24);
    return const Color(0xFFF87171);
  }

  @override
  Widget build(BuildContext context) => Padding(
    // padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 6),
    padding: EdgeInsets.symmetric(horizontal: 6.5.w, vertical: 1.h),

    child: Container(
      padding: EdgeInsets.all(4.w),
      decoration: BoxDecoration(
        color: const Color(0xFF0D1117),
        borderRadius: BorderRadius.circular(3.w),
        border: Border.all(color: color.withOpacity(0.22), width: 0.4.w),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.07),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          AnimatedBuilder(
            animation: heartAnim,
            builder: (_, child) =>
                Transform.scale(scale: heartAnim.value, child: child!),
            child: Container(
              width: 7.w,
              height: 10.w,
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.favorite_rounded, color: color, size: 4.w),
            ),
          ),
          SizedBox(width: 3.w),

          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${result.bpm.round()}',
                    style: TextStyle(
                      color: color,
                      fontSize: 20.sp,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.only(bottom: 8, left: 4),
                    child: Text(
                      'BPM',
                      style: TextStyle(
                        color: Color(0xFF475569),
                        fontSize: 13.sp,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  SizedBox(height: 0.9.h),
// In UI, show HRV only if:
// if (_result!.hrv > 0 && _result!.quality >= 0.3)
//   Text('HRV: ${_result!.hrv.toStringAsFixed(0)} ms')
// else
//   Text('HRV: insufficient signal quality'),
                  Text(
                    'HRV: ${result.hrv > 0 ? result.hrv.toStringAsFixed(1) + " ms" : "--"}',
                    style: TextStyle(color: Colors.white70, fontSize: 13.sp),
                  ),
                  SizedBox(height: 0.5.h, width: 0.5.w),

                  Text(
                    result.hrv > 50
                        ? 'Good recovery'
                        : result.hrv > 20
                        ? 'Normal'
                        : result.hrv > 0
                        ? 'Low HRV'
                        : '',
                    style: TextStyle(
                      color: _zoneColor(result.bpm),
                      fontSize: 13.sp,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              Text(
                result.bpm.toString(),
                style: TextStyle(
                  color: color.withOpacity(0.8),
                  fontSize: 13.sp,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const Spacer(),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Stat('Samples', '$sampleCount'),
              SizedBox(height: 1.5.h),
              Stat('Duration', '${(sampleCount / 10).toInt()}s'),
            ],
          ),
        ],
      ),
    ),
  );
}

class Stat extends StatelessWidget {
  final String label, value;
  const Stat(this.label, this.value);
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Text(
        value,
        style: TextStyle(
          color: Colors.white,
          fontSize: 14.sp,
          fontWeight: FontWeight.w700,
        ),
      ),
      Text(
        label,
        style: TextStyle(color: Color(0xFF475569), fontSize: 13.sp),
      ),
    ],
  );
}
