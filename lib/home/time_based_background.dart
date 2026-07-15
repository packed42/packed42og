import 'package:flutter/material.dart';

// Import the scaling utility

Color getBackgroundColorForHour(int hour) {
  if (hour >= 6 && hour < 12) {
    // Morning
    return const Color.fromARGB(255, 255, 255, 255);
  } else if (hour >= 12 && hour < 17) {
    // Afternoon
    return const Color.fromARGB(255, 255, 255, 255);
  } else if (hour >= 17 && hour < 20) {
    // Evening
    return const Color.fromARGB(255, 255, 255, 255);
  } else {
    // Night
    return const Color.fromARGB(255, 255, 255, 255);
  }
}
