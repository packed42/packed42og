import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import 'cart_model.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:packed42/core/logger.dart';

class WeeklyOrder {
  final String id;
  final DateTime date;
  final String itemTitle;
  final double price;
  final int quantity;
  final String location;
  final String time;
  final bool isScheduled;
  final String category;
  final String day;
  final List<String> items;
  final DateTime? createdAt;
  final String? mealType;

  WeeklyOrder({
    required this.id,
    required this.date,
    required this.itemTitle,
    required this.price,
    required this.quantity,
    required this.location,
    required this.time,
    required this.isScheduled,
    required this.category,
    required this.day,
    required this.items,
    this.createdAt,
    this.mealType,
  });

  WeeklyOrder copyWith({
    String? id,
    DateTime? date,
    String? itemTitle,
    double? price,
    int? quantity,
    String? location,
    String? time,
    bool? isScheduled,
    String? category,
    String? day,
    List<String>? items,
    DateTime? createdAt,
    String? mealType,
  }) {
    return WeeklyOrder(
      id: id ?? this.id,
      date: date ?? this.date,
      itemTitle: itemTitle ?? this.itemTitle,
      price: price ?? this.price,
      quantity: quantity ?? this.quantity,
      location: location ?? this.location,
      time: time ?? this.time,
      isScheduled: isScheduled ?? this.isScheduled,
      category: category ?? this.category,
      day: day ?? this.day,
      items: items ?? this.items,
      createdAt: createdAt ?? this.createdAt,
      mealType: mealType ?? this.mealType,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'quantity': quantity,
      'price': price,
    };
  }

  factory WeeklyOrder.fromMap(Map<String, dynamic> map) {
    return WeeklyOrder(
      id: map['id'],
      date: DateTime.parse(map['date'] ?? DateTime.now().toIso8601String()),
      itemTitle: map['itemTitle'] ?? 'Unknown Item',
      price: map['price']?.toDouble() ?? 0.0,
      quantity: map['quantity'] ?? 1,
      location: map['location'] ?? 'Campus Cafe',
      time: map['time'] ?? '12:00 PM',
      isScheduled: map['isScheduled'] ?? false,
      category: map['category'] ?? 'Mixed',
      day: map['day'] ?? 'Monday',
      items: (map['items'] as List<dynamic>?)?.cast<String>() ?? ['Unknown Item'],
    );
  }
}

class WeeklyOrderModel extends ChangeNotifier {
  final List<WeeklyOrder> _orders = [];
  String _selectedTime = '12:00 PM';
  String _selectedLocation = 'Campus Cafe';

  List<WeeklyOrder> get orders => _orders;
  String get selectedTime => _selectedTime;
  String get selectedLocation => _selectedLocation;

  int get totalItems => _orders.fold(0, (sum, order) => sum + order.quantity);
  double get totalPrice =>
      _orders.fold(0, (sum, order) => sum + order.price * order.quantity);

  void removeOrderFromLocalList(String orderId) {
    _orders.removeWhere((order) => order.id == orderId);
    notifyListeners();
  }

  void updateOrderInLocalList(WeeklyOrder updatedOrder) {
    final index = _orders.indexWhere((order) => order.id == updatedOrder.id);
    if (index != -1) {
      _orders[index] = updatedOrder;
      notifyListeners();
    }
  }

  Future<void> removeOrder(String orderId, String userId) async {
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('weekly_orders')
          .doc(orderId)
          .delete();
      _orders.removeWhere((order) => order.id == orderId);
      notifyListeners();
    } catch (e) {
      appLogger.e('Error removing order: $e');
      rethrow;
    }
  }

  Future<void> updateOrderQuantity(
    String orderId,
    int newQuantity,
    String userId,
  ) async {
    try {
      if (newQuantity > 0) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('weekly_orders')
            .doc(orderId)
            .update({'quantity': newQuantity});
        final orderIndex = _orders.indexWhere((order) => order.id == orderId);
        if (orderIndex != -1) {
          _orders[orderIndex] = _orders[orderIndex].copyWith(quantity: newQuantity);
          notifyListeners();
        }
      } else {
        await removeOrder(orderId, userId);
      }
    } catch (e) {
      appLogger.e('Error updating order quantity: $e');
      rethrow;
    }
  }

  Future<void> updateOrder(WeeklyOrder order, String userId) async {
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('weekly_orders')
          .doc(order.id)
          .update({'quantity': order.quantity, 'location': order.location});
      final index = _orders.indexWhere((o) => o.id == order.id);
      if (index != -1) {
        _orders[index] = order;
        notifyListeners();
      }
    } catch (e) {
      appLogger.e('Error updating order: $e');
      rethrow;
    }
  }

  Future<void> addOrderToFirestore(WeeklyOrder order, String userId) async {
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('weekly_orders')
          .doc(order.id)
          .set({
            'id': order.id,
            'itemTitle': order.itemTitle,
            'price': order.price,
            'quantity': order.quantity,
            'date': order.date.toIso8601String(),
            'time': order.time,
            'location': order.location,
            'isScheduled': order.isScheduled,
            'category': order.category,
            'day': order.day,
            'items': order.items,
            'createdAt': FieldValue.serverTimestamp(),
          });
    } catch (e) {
      appLogger.e('Error saving order to Firestore: $e');
    }
  }

  Future<void> loadOrdersFromFirestore(String userId) async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('weekly_orders')
          .orderBy('createdAt', descending: true)
          .get();

      _orders.clear();
      for (var doc in snapshot.docs) {
        final data = doc.data();
        try {
          final List<String> itemsList = _parseItemsList(data);
          final createdAtTimestamp = data['createdAt'] as Timestamp?;
          final date = DateTime.parse(data['date']);

          _orders.add(WeeklyOrder(
            id: data['id']?.toString() ?? doc.id,
            date: date,
            itemTitle: data['itemTitle']?.toString() ?? 'Unknown Order',
            price: (data['price'] as num?)?.toDouble() ?? 0.0,
            quantity: (data['quantity'] as num?)?.toInt() ?? 1,
            location: data['location']?.toString() ?? 'Campus Cafe',
            time: data['time']?.toString() ?? '12:00 PM',
            isScheduled: data['isScheduled'] as bool? ?? false,
            category: data['category']?.toString() ?? 'Mixed',
            day: data['day']?.toString() ?? DateFormat('EEEE').format(date),
            items: itemsList,
            createdAt: createdAtTimestamp?.toDate(),
            mealType: data['mealType']?.toString(),
          ));
        } catch (e) {
          appLogger.e('Error parsing weekly order data: $e');
        }
      }

      // ✅ FIX: clearExpiredOrders called here, not in notifyListeners
      clearExpiredOrders();
      notifyListeners();
    } catch (e) {
      appLogger.e('Error loading weekly orders from Firestore: $e');
    }
  }

  Future<void> loadAllOrders(String userId) async {
    try {
      final weeklyOrdersSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('weekly_orders')
          .orderBy('createdAt', descending: true)
          .get();

      final quickOrdersSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('orders')
          .where('isScheduled', isEqualTo: false)
          .orderBy('createdAt', descending: true)
          .get();

      _orders.clear();

      for (var doc in weeklyOrdersSnapshot.docs) {
        final data = doc.data();
        try {
          final List<String> itemsList = _parseItemsList(data);
          final createdAtTimestamp = data['createdAt'] as Timestamp?;
          final date = DateTime.parse(data['date']);
          _orders.add(WeeklyOrder(
            id: data['id']?.toString() ?? doc.id,
            date: date,
            itemTitle: data['itemTitle']?.toString() ?? 'Unknown Order',
            price: (data['price'] as num?)?.toDouble() ?? 0.0,
            quantity: (data['quantity'] as num?)?.toInt() ?? 1,
            location: data['location']?.toString() ?? 'Campus Cafe',
            time: data['time']?.toString() ?? '12:00 PM',
            isScheduled: true,
            category: data['category']?.toString() ?? 'Mixed',
            day: data['day']?.toString() ?? DateFormat('EEEE').format(date),
            items: itemsList,
            createdAt: createdAtTimestamp?.toDate(),
            mealType: data['mealType']?.toString(),
          ));
        } catch (e) {
          appLogger.e('Error parsing weekly order data: $e');
        }
      }

      for (var doc in quickOrdersSnapshot.docs) {
        final data = doc.data();
        try {
          final List<String> itemsList = _parseItemsList(data);
          final createdAtTimestamp = data['createdAt'] as Timestamp?;
          final date = DateTime.parse(data['date']);
          _orders.add(WeeklyOrder(
            id: doc.id,
            date: date,
            itemTitle: _generateItemTitleFromData(data),
            price: (data['totalPrice'] as num?)?.toDouble() ?? 0.0,
            quantity: _calculateTotalQuantity(data),
            location: data['location']?.toString() ?? 'Campus Cafe',
            time: data['time']?.toString() ?? '12:00 PM',
            isScheduled: false,
            category: 'Mixed',
            day: DateFormat('EEEE').format(date),
            items: itemsList,
            createdAt: createdAtTimestamp?.toDate(),
          ));
        } catch (e) {
          appLogger.e('Error parsing quick order data: $e');
        }
      }

      // ✅ FIX: clearExpiredOrders called here, not in notifyListeners
      clearExpiredOrders();
      notifyListeners();
    } catch (e) {
      appLogger.e('Error loading all orders from Firestore: $e');
    }
  }

  /// Parse the items list field from Firestore data, handling both String
  /// and Map<String, dynamic> formats.
  List<String> _parseItemsList(Map<String, dynamic> data) {
    if (data['items'] != null) {
      return (data['items'] as List<dynamic>).map((item) {
        if (item is String) return item;
        if (item is Map<String, dynamic> && item['title'] != null) {
          return item['title'].toString();
        }
        return item.toString();
      }).toList();
    }
    return [data['itemTitle']?.toString() ?? 'Unknown Item'];
  }

  String _generateItemTitleFromData(Map<String, dynamic> data) {
    final items = data['items'] as List<dynamic>?;
    if (items == null || items.isEmpty) {
      return data['itemTitle'] ?? 'Unknown Order';
    }
    if (items.length == 1) {
      return items.first['title'] ?? 'Single Item';
    }
    String firstItem = items.first['title'] ?? 'Item';
    return '$firstItem +${items.length - 1} more';
  }

  int _calculateTotalQuantity(Map<String, dynamic> data) {
    final items = data['items'] as List<dynamic>?;
    if (items == null) return 1;
    return items.fold(0, (sum, item) => sum + (item['quantity'] as int? ?? 1));
  }

  void setSelectedTime(String time) {
    _selectedTime = time;
    notifyListeners();
  }

  void setSelectedLocation(String location) {
    _selectedLocation = location;
    notifyListeners();
  }

  List<Map<String, dynamic>> get groupedOrderDays {
    final now = DateTime.now();
    final firstDayOfMonth = DateTime(now.year, now.month, 1);
    DateTime firstMonday;

    if (firstDayOfMonth.weekday == DateTime.monday) {
      firstMonday = firstDayOfMonth;
    } else {
      firstMonday = firstDayOfMonth.subtract(
        Duration(days: firstDayOfMonth.weekday - DateTime.monday),
      );
    }

    final formatter = DateFormat('EEE, MMM d');
    final Map<String, Map<String, List<WeeklyOrder>>> grouped = {};

    for (var order in _orders.where((order) => order.isScheduled)) {
      bool isInCurrentMonthWeeks = false;
      for (int i = 0; i < 4; i++) {
        final weekStart = firstMonday.add(Duration(days: i * 7));
        final weekEnd = weekStart.add(const Duration(days: 6));
        if (weekStart.month > now.month && i > 0) break;
        if (weekEnd.month < now.month && i > 0) continue;
        if (order.date.isAfter(weekStart.subtract(const Duration(days: 1))) &&
            order.date.isBefore(weekEnd.add(const Duration(days: 1)))) {
          isInCurrentMonthWeeks = true;
          break;
        }
      }
      if (isInCurrentMonthWeeks) {
        final dateStr = formatter.format(order.date);
        grouped.putIfAbsent(dateStr, () => {});
        grouped[dateStr]!.putIfAbsent(order.time, () => []);
        grouped[dateStr]![order.time]!.add(order);
      }
    }

    final result = grouped.entries.map((entry) {
      final date = DateFormat('EEE, MMM d').parse(entry.key);
      return {
        'date': entry.key,
        'dateObj': date,
        'ordersByTime': entry.value,
      };
    }).toList()
      ..sort(
        (a, b) => (a['dateObj'] as DateTime).compareTo(b['dateObj'] as DateTime),
      );

    return result;
  }

  List<WeeklyOrder> getOrdersForDate(DateTime date, {bool? isScheduled}) {
    final formatter = DateFormat('yyyy-MM-dd');
    final targetDate = formatter.format(date);
    return _orders.where((order) {
      final matchesDate = formatter.format(order.date) == targetDate;
      return matchesDate && (isScheduled == null || order.isScheduled == isScheduled);
    }).toList();
  }

  bool hasOrdersOnDate(DateTime date) {
    return getOrdersForDate(date, isScheduled: true).isNotEmpty;
  }

  void addOrder(WeeklyOrder order) {
    _orders.add(order);
    if (kDebugMode) print('Added order: ${order.itemTitle}');
    notifyListeners();
  }

  void editOrder(
    String id, {
    required DateTime date,
    required String time,
    required String location,
  }) {
    final index = _orders.indexWhere((order) => order.id == id);
    if (index != -1) {
      final oldOrder = _orders[index];
      _orders[index] = WeeklyOrder(
        id: oldOrder.id,
        date: date,
        itemTitle: oldOrder.itemTitle,
        price: oldOrder.price,
        quantity: oldOrder.quantity,
        location: location,
        time: time,
        isScheduled: oldOrder.isScheduled,
        category: oldOrder.category,
        day: oldOrder.day,
        items: oldOrder.items,
        createdAt: oldOrder.createdAt,
        mealType: oldOrder.mealType,
      );
      if (kDebugMode) {
        print('Edited order ${oldOrder.itemTitle} to $time, $location');
      }
      notifyListeners();
    }
  }

  void updateOrderContents({
    required DateTime date,
    required String time,
    required List<CartItem> newItems,
  }) {
    if (newItems.isEmpty) {
      if (kDebugMode) print('updateOrderContents called with empty newItems');
      return;
    }
    final formatter = DateFormat('yyyy-MM-dd');
    final targetDate = formatter.format(date);
    _orders.removeWhere(
      (order) =>
          formatter.format(order.date) == targetDate &&
          order.time == time &&
          order.isScheduled,
    );
    for (var item in newItems) {
      final orderId = const Uuid().v4();
      _orders.add(WeeklyOrder(
        id: orderId,
        date: date,
        itemTitle: item.item.title,
        price: item.item.price,
        quantity: item.quantity,
        location: _selectedLocation,
        time: time,
        isScheduled: true,
        category: item.item.category,
        day: DateFormat('EEEE').format(date),
        items: [item.item.title],
        mealType: _getMealTypeFromTime(time),
      ));
    }
    notifyListeners();
  }

  String _getMealTypeFromTime(String timeStr) {
    final format = DateFormat('h:mm a');
    try {
      final dt = format.parse(timeStr);
      final hour = dt.hour;
      if (hour >= 6 && hour < 11) return 'Breakfast';
      if (hour >= 11 && hour < 17) return 'Lunch';
      return 'Dinner';
    } catch (e) {
      appLogger.e('Error parsing time: $timeStr, $e');
      return 'Unknown';
    }
  }

  void clearOrders() {
    _orders.clear();
    if (kDebugMode) print('Cleared all orders');
    notifyListeners();
  }

  // ✅ FIX: This is now a plain method, NOT an override of notifyListeners.
  // Called explicitly after loading data, not on every UI rebuild.
  void clearExpiredOrders() {
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month);
    _orders.removeWhere((order) => order.date.isBefore(currentMonth));
  }
}
