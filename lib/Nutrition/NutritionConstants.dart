import 'package:flutter/material.dart';

// Import the scaling utility

class NutritionConstants {
  static const Color backgroundColor = Color(0xFFF5F5F5);
  static const Color buttonColor = Color.fromARGB(255, 255, 123, 57); // Orange
  static const Color buttonTextColor = Colors.white;
  static const double buttonBorderWidth = 2.0;
  static const Color buttonBorderColor = Colors.white;
  static const double buttonBorderRadius = 12.0;
  static const double containerBorderRadius = 20.0;
  static const EdgeInsets containerPadding = EdgeInsets.all(16);
  static const BoxShadow containerShadow = BoxShadow(
    color: Color.fromRGBO(0, 0, 0, 0.1),
    spreadRadius: 1,
    blurRadius: 5,
    offset: Offset(0, 3),
  );
}
