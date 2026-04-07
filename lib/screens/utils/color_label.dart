
import 'package:flutter/material.dart';

Map<String, dynamic> getZone(double bpm) {
  if (bpm < 60) {
    return {'color': const Color(0xFF38BDF8), 'label': 'Low'};
  } else if (bpm < 100) {
    return {'color': const Color(0xFF4ADE80), 'label': 'Normal'};
  } else if (bpm < 140) {
    return {'color': const Color(0xFFFBBF24), 'label': 'Elevated'};
  } else {
    return {'color': const Color(0xFFF87171), 'label': 'High'};
  }
}