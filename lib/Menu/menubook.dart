/// Firestore helpers for menu items.
///
/// ✅ FIX: The duplicate [MenuItem] class that was defined here has been
/// removed. Use [MenuItem] from 'package:packed42/domain/models/menu_item.dart'
/// everywhere. This file now only contains Firestore fetch/seed helpers.
library;

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:packed42/core/logger.dart';
import 'package:packed42/domain/models/menu_item.dart';

export 'package:packed42/domain/models/menu_item.dart';

List<MenuItem> createDefaultMenuItems() {
  return [
    const MenuItem(
      icon: Icons.fastfood,
      title: 'Burger',
      calories: 500,
      protein: 20,
      carbs: 60,
      fats: 15,
      price: 8.50,
      category: 'Meals',
      imageUrl:
          'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?w=400',
      description: 'Juicy beef patty with fresh lettuce, tomato & cheese',
      isFeatured: true,
    ),
    const MenuItem(
      icon: Icons.local_drink,
      title: 'Cola',
      calories: 150,
      protein: 5,
      carbs: 30,
      fats: 2,
      price: 3.99,
      category: 'Beverages',
      imageUrl:
          'https://images.unsplash.com/photo-1622483767028-3f66f32aef97?w=400',
      description: 'Ice-cold classic carbonated cola',
    ),
    const MenuItem(
      icon: Icons.local_drink,
      title: 'Juice',
      calories: 150,
      protein: 5,
      carbs: 30,
      fats: 2,
      price: 3.99,
      category: 'Beverages',
      imageUrl:
          'https://images.unsplash.com/photo-1600271886742-f049cd451bba?w=400',
      description: 'Freshly squeezed seasonal fruit juice',
    ),
    const MenuItem(
      icon: Icons.cake,
      title: 'Desserts',
      calories: 300,
      protein: 5,
      carbs: 50,
      fats: 10,
      price: 5.99,
      category: 'Desserts',
      imageUrl:
          'https://images.unsplash.com/photo-1578985545062-69928b1d9587?w=400',
      description: 'Indulgent daily-made dessert selection',
    ),
    const MenuItem(
      icon: Icons.local_pizza,
      title: 'Pizza',
      calories: 800,
      protein: 30,
      carbs: 100,
      fats: 40,
      price: 12.99,
      category: 'Meals',
      imageUrl:
          'https://images.unsplash.com/photo-1565299624946-b28f40a0ca4b?w=400',
      description: 'Stone-baked pizza with mozzarella & fresh toppings',
      isFeatured: true,
    ),
    const MenuItem(
      icon: Icons.restaurant,
      title: 'Salad',
      calories: 200,
      protein: 10,
      carbs: 25,
      fats: 5,
      price: 6.99,
      category: 'Sides',
      imageUrl:
          'https://images.unsplash.com/photo-1540420773420-3366772f4999?w=400',
      description: 'Crisp garden salad with house dressing',
    ),
  ];
}

Future<List<MenuItem>> fetchMenuItems() async {
  try {
    final snapshot = await FirebaseFirestore.instance
        .collection('menu_items')
        .get();
    appLogger.i('menu_items snapshot size: ${snapshot.docs.length}');

    if (snapshot.docs.isEmpty) {
      appLogger.i('Firestore is empty — seeding default menu items');
      final defaultItems = createDefaultMenuItems();
      for (var item in defaultItems) {
        await FirebaseFirestore.instance
            .collection('menu_items')
            .add(item.toFirestore());
      }
      appLogger.i('Seeded ${defaultItems.length} default items');
      return defaultItems;
    }

    return snapshot.docs
        .map((doc) => MenuItem.fromFirestore(doc.data()))
        .toList();
  } catch (e) {
    appLogger.e('Error fetching menu items: $e');
    return createDefaultMenuItems();
  }
}
