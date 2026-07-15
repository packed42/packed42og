import 'package:flutter/material.dart';

/// The single canonical [MenuItem] model used throughout the app.
///
/// Macro fields (protein, carbs, fats) use [double] to match Firestore data.
/// Replaces three previous duplicates:
///   - lib/Menu/menubook.dart  MenuItem
///   - lib/Menu/models/models.dart  MenuItem
///   - lib/Menu/models/menu_item.dart MenuItem
class MenuItem {
  final IconData icon;
  final String title;
  final int calories;
  final double protein;
  final double carbs;
  final double fats;
  final double price;
  final String category;
  final String? imageUrl;
  final String? description;

  /// Controlled via the admin page — set `isFeatured: true` in Firestore
  /// to surface the item inside the Featured section at the top of the
  /// preset item picker.
  final bool isFeatured;

  const MenuItem({
    required this.icon,
    required this.title,
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fats,
    required this.price,
    required this.category,
    this.imageUrl,
    this.description,
    this.isFeatured = false,
  });

  factory MenuItem.fromFirestore(Map<String, dynamic> data) {
    return MenuItem(
      icon: _mapIconNameToIconData(data['icon'] as String? ?? 'fastfood'),
      title: data['title'] as String? ?? 'Unknown',
      calories: data['calories'] as int? ?? 0,
      protein: (data['protein'] as num?)?.toDouble() ?? 0.0,
      carbs: (data['carbs'] as num?)?.toDouble() ?? 0.0,
      fats: (data['fats'] as num?)?.toDouble() ?? 0.0,
      price: (data['price'] as num?)?.toDouble() ?? 0.0,
      category: data['category'] as String? ?? 'Other',
      imageUrl: data['imageUrl'] as String?,
      description: data['description'] as String?,
      isFeatured: data['isFeatured'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'icon': _mapIconDataToIconName(icon),
      'title': title,
      'calories': calories,
      'protein': protein,
      'carbs': carbs,
      'fats': fats,
      'price': price,
      'category': category,
      'imageUrl': imageUrl,
      'description': description,
      'isFeatured': isFeatured,
    };
  }

  static IconData _mapIconNameToIconData(String iconName) {
    const iconMap = {
      'fastfood': Icons.fastfood,
      'local_drink': Icons.local_drink,
      'cake': Icons.cake,
      'local_pizza': Icons.local_pizza,
      'restaurant': Icons.restaurant,
      'add_box': Icons.add_box,
    };
    return iconMap[iconName] ?? Icons.food_bank;
  }

  static String _mapIconDataToIconName(IconData icon) {
    final iconMap = {
      Icons.fastfood: 'fastfood',
      Icons.local_drink: 'local_drink',
      Icons.cake: 'cake',
      Icons.local_pizza: 'local_pizza',
      Icons.restaurant: 'restaurant',
      Icons.add_box: 'add_box',
    };
    return iconMap[icon] ?? 'food_bank';
  }
}
