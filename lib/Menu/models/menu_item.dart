// lib/Menu/models/menu_item.dart
import 'package:flutter/material.dart';

class MenuItem {
  final IconData icon;
  final String title;
  final int calories;
  final int protein;
  final int carbs;
  final int fats;
  final double price;
  final String category;

  const MenuItem({
    required this.icon,
    required this.title,
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fats,
    required this.price,
    required this.category,
  });
}
