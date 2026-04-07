
import 'package:flutter/material.dart';
import 'package:sizer/sizer.dart';

class QualityBar extends StatelessWidget {
  final double quality;
  const QualityBar({required this.quality});
  @override
  Widget build(BuildContext context) {
    final c = quality > 0.7
        ? const Color(0xFF4ADE80)
        : quality > 0.4
            ? const Color(0xFFFBBF24)
            : const Color(0xFFF87171);
    final label = quality > 0.7 ? 'Good' : quality > 0.4 ? 'Fair' : 'Poor';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF0D1117), borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.withOpacity(0.2), width: 1),
      ),
      child: Row(children: [
         Text('Signal Quality', style: TextStyle(
            color: Color(0xFF94A3B8), fontSize: 12.sp)),
        const Spacer(),
        SizedBox(width: 100,
          child: ClipRRect(borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: quality, minHeight: 6,
              backgroundColor: Colors.white.withOpacity(0.06),
              valueColor: AlwaysStoppedAnimation(c)))),
         SizedBox(width: 10),
        Text(label, style: TextStyle(
            color: c, fontSize: 12.sp, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}
