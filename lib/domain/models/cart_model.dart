import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'menu_item.dart';

class CartItem {
  final MenuItem item;
  int quantity;

  CartItem({required this.item, this.quantity = 1});

  double get totalPrice => item.price * quantity;
  int get totalCalories => item.calories * quantity;
  double get totalProtein => item.protein * quantity;
  double get totalCarbs => item.carbs * quantity;
  double get totalFats => item.fats * quantity;

  CartItem copyWith({MenuItem? item, int? quantity}) {
    return CartItem(
      item: item ?? this.item,
      quantity: quantity ?? this.quantity,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'item': {
        'title': item.title,
        'price': item.price,
        'calories': item.calories,
        'protein': item.protein,
        'carbs': item.carbs,
        'fats': item.fats,
        'category': item.category,
        'iconCodePoint': item.icon.codePoint,
        'iconFontFamily': item.icon.fontFamily ?? 'MaterialIcons',
        'iconFontPackage': item.icon.fontPackage,
        'imageUrl': item.imageUrl,
      },
      'quantity': quantity,
    };
  }

  static IconData _getIconFromCodePoint(int? codePoint) {
    const iconMap = {
      0xe3af: Icons.fastfood,
      0xe3b0: Icons.local_drink,
      0xe3b1: Icons.cake,
      0xe3b2: Icons.local_pizza,
      0xe3b3: Icons.restaurant,
      0xe3b4: Icons.add_box,
      0xe000: Icons.error,
    };
    return iconMap[codePoint] ?? Icons.fastfood;
  }

  factory CartItem.fromJson(Map<String, dynamic> json) {
    final itemJson = json['item'] ?? {};
    final iconData = _getIconFromCodePoint(itemJson['iconCodePoint']);
    return CartItem(
      item: MenuItem(
        title: itemJson['title'] ?? '',
        price: (itemJson['price'] ?? 0).toDouble(),
        calories: itemJson['calories'] ?? 0,
        protein: (itemJson['protein'] ?? 0).toDouble(),
        carbs: (itemJson['carbs'] ?? 0).toDouble(),
        fats: (itemJson['fats'] ?? 0).toDouble(),
        category: itemJson['category'] ?? '',
        icon: iconData,
        imageUrl: itemJson['imageUrl'],
      ),
      quantity: json['quantity'] ?? 1,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CartItem &&
        other.item.title == item.title &&
        other.quantity == quantity;
  }

  @override
  int get hashCode => Object.hash(item.title, quantity);
}

class CartModel with ChangeNotifier {
  final List<CartItem> _items = [];
  CartItem? _lastAddedItem;
  final List<Map<String, dynamic>> _orderHistory = [];
  DateTime? _lastOrderTimestamp;

  List<CartItem> get items => List.unmodifiable(_items);
  CartItem? get lastAddedItem => _lastAddedItem;
  List<Map<String, dynamic>> get orderHistory =>
      List.unmodifiable(_orderHistory);
  DateTime? get lastOrderTimestamp => _lastOrderTimestamp;

  int get totalItems => _items.fold(0, (sum, item) => sum + item.quantity);
  double get totalPrice =>
      _items.fold(0.0, (sum, item) => sum + item.totalPrice);
  int get totalCalories =>
      _items.fold(0, (sum, item) => sum + item.totalCalories);
  double get totalProtein =>
      _items.fold(0.0, (sum, item) => sum + item.totalProtein);
  double get totalCarbs =>
      _items.fold(0.0, (sum, item) => sum + item.totalCarbs);
  double get totalFats =>
      _items.fold(0.0, (sum, item) => sum + item.totalFats);

  CartModel() {
    _loadCartFromPrefs();
    _loadOrderHistory();
  }

  void addItem(MenuItem item, {int quantity = 1}) {
    final index = _items.indexWhere((c) => c.item.title == item.title);
    if (index != -1) {
      _items[index] = CartItem(
        item: _items[index].item,
        quantity: _items[index].quantity + quantity,
      );
    } else {
      _items.add(CartItem(item: item, quantity: quantity));
    }
    _lastAddedItem = CartItem(item: item, quantity: quantity);
    _saveCartToPrefs();
    notifyListeners();
  }

  void removeItem(String itemTitle) {
    _items.removeWhere((c) => c.item.title == itemTitle);
    _saveCartToPrefs();
    notifyListeners();
  }

  void updateQuantity(String itemTitle, int quantity) {
    if (quantity <= 0) {
      removeItem(itemTitle);
      return;
    }
    final index = _items.indexWhere((c) => c.item.title == itemTitle);
    if (index != -1) {
      _items[index] = CartItem(item: _items[index].item, quantity: quantity);
      _saveCartToPrefs();
      notifyListeners();
    }
  }

  void clearCart() {
    _items.clear();
    _lastAddedItem = null;
    _saveCartToPrefs();
    notifyListeners();
  }

  void completeOrder({String? orderId, DateTime? timestamp}) {
    if (_items.isEmpty) return;

    final ts = timestamp ?? DateTime.now();
    final order = {
      'id': orderId ?? ts.millisecondsSinceEpoch.toString(),
      'timestamp': ts.toIso8601String(),
      'items': _items.map((c) => c.toJson()).toList(),
      'totalPrice': totalPrice,
      'totalCalories': totalCalories,
      'totalProtein': totalProtein,
      'totalCarbs': totalCarbs,
      'totalFats': totalFats,
    };

    _orderHistory.insert(0, order);
    _lastOrderTimestamp = ts;
    _saveOrderHistory();
    clearCart();
  }

  bool cancelLastOrder() {
    if (_orderHistory.isEmpty || _lastOrderTimestamp == null) return false;

    if (DateTime.now().difference(_lastOrderTimestamp!).inMinutes <= 10) {
      final lastOrder = _orderHistory.removeAt(0);
      _items.addAll(
        (lastOrder['items'] as List)
            .map((json) => CartItem.fromJson(json as Map<String, dynamic>))
            .toList(),
      );
      _lastOrderTimestamp = null;
      _saveCartToPrefs();
      _saveOrderHistory();
      notifyListeners();
      return true;
    }
    return false;
  }

  bool canCancelOrder() =>
      _lastOrderTimestamp != null &&
      DateTime.now().difference(_lastOrderTimestamp!).inMinutes <= 10;

  Future<void> _saveCartToPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'cart',
      json.encode(_items.map((c) => c.toJson()).toList()),
    );
    await prefs.setString(
      'lastOrderTimestamp',
      _lastOrderTimestamp?.toIso8601String() ?? '',
    );
  }

  Future<void> _loadCartFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final cartStr = prefs.getString('cart');
    final lastTsStr = prefs.getString('lastOrderTimestamp');

    if (cartStr != null) {
      try {
        final data = json.decode(cartStr) as List<dynamic>;
        _items.clear();
        _items.addAll(
          data.map((j) => CartItem.fromJson(j as Map<String, dynamic>)),
        );
      } catch (e) {
        if (kDebugMode) print('Error loading cart: $e');
      }
    }

    if (lastTsStr != null && lastTsStr.isNotEmpty) {
      _lastOrderTimestamp = DateTime.tryParse(lastTsStr);
    }

    _lastAddedItem = null;
    notifyListeners();
  }

  Future<void> _saveOrderHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('orderHistory', json.encode(_orderHistory));
  }

  Future<void> _loadOrderHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final historyStr = prefs.getString('orderHistory');
    if (historyStr != null) {
      try {
        final data = json.decode(historyStr) as List<dynamic>;
        _orderHistory.clear();
        _orderHistory.addAll(data.cast<Map<String, dynamic>>());
      } catch (e) {
        if (kDebugMode) print('Error loading order history: $e');
      }
    }
  }

  bool containsItem(String title) => _items.any((c) => c.item.title == title);
  bool get isEmpty => _items.isEmpty;
  bool get isNotEmpty => _items.isNotEmpty;

  int getItemQuantity(String title) {
    final index = _items.indexWhere((c) => c.item.title == title);
    return index != -1 ? _items[index].quantity : 0;
  }

  Map<String, dynamic> getCartSummary() => {
    'totalItems': totalItems,
    'totalPrice': totalPrice,
    'totalCalories': totalCalories,
    'totalProtein': totalProtein,
    'totalCarbs': totalCarbs,
    'totalFats': totalFats,
    'itemCount': _items.length,
  };

  Map<String, List<CartItem>> getItemsByCategory() {
    final categorized = <String, List<CartItem>>{};
    for (var c in _items) {
      categorized.putIfAbsent(c.item.category, () => []).add(c);
    }
    return categorized;
  }

  @override
  String toString() =>
      'CartModel{items: ${_items.length}, totalItems: $totalItems, totalPrice: $totalPrice}';
}
