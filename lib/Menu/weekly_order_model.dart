import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import 'cart_models.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:logger/logger.dart';

final logger = Logger();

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
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'quantity': quantity,
      'price': price,
      // Add other properties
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
      items:
          (map['items'] as List<dynamic>?)?.cast<String>() ?? ['Unknown Item'],
    );
  }
}

class WeeklyOrderModel extends ChangeNotifier {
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

      // Remove from the local list
      _orders.removeWhere((order) => order.id == orderId);
      notifyListeners();
    } catch (e) {
      logger.e('Error removing order: $e');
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

        // Update local list
        final orderIndex = _orders.indexWhere((order) => order.id == orderId);
        if (orderIndex != -1) {
          _orders[orderIndex] = _orders[orderIndex].copyWith(
            quantity: newQuantity,
          );
          notifyListeners();
        }
      } else {
        // If quantity becomes 0, remove the order
        await removeOrder(orderId, userId);
      }
    } catch (e) {
      logger.e('Error updating order quantity: $e');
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

      // Update the local list
      final index = orders.indexWhere((o) => o.id == order.id);
      if (index != -1) {
        orders[index] = order;
        notifyListeners();
      }
    } catch (e) {
      logger.e('Error updating order: $e');
      rethrow;
    }
  }

  final List<WeeklyOrder> _orders = [];

  Future<void> addOrderToFirestore(WeeklyOrder order, String userId) async {
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('weekly_orders')
          .doc(order.id) // Use the order ID as document ID for consistency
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
      logger.e('Error saving order to Firestore: $e');
    }
  }

  // FIXED: Load from 'weekly_orders' collection instead of 'orders'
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
          // FIXED: Properly convert List<dynamic> to List<String>
          final List<String> itemsList;
          if (data['items'] != null) {
            itemsList = (data['items'] as List<dynamic>).map((item) {
              if (item is String) {
                return item;
              } else if (item is Map<String, dynamic> &&
                  item['title'] != null) {
                return item['title'].toString();
              } else {
                return item.toString();
              }
            }).toList();
          } else {
            itemsList = [data['itemTitle']?.toString() ?? 'Unknown Item'];
          }

          final createdAtTimestamp = data['createdAt'] as Timestamp?;
          final date = DateTime.parse(data['date']);

          _orders.add(
            WeeklyOrder(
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
            ),
          );
        } catch (e) {
          logger.e('Error parsing weekly order data: $e');
          logger.e('Problematic data: $data');
        }
      }
      notifyListeners();
    } catch (e) {
      logger.e('Error loading weekly orders from Firestore: $e');
    }
  }

  // Helper method to load both quick orders and scheduled orders
  Future<void> loadAllOrders(String userId) async {
    try {
      // Load scheduled orders from weekly_orders
      final weeklyOrdersSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('weekly_orders')
          .orderBy('createdAt', descending: true)
          .get();

      // Load quick orders from orders collection
      final quickOrdersSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('orders')
          .where('isScheduled', isEqualTo: false)
          .orderBy('createdAt', descending: true)
          .get();

      _orders.clear();

      // Process weekly orders (scheduled)
      for (var doc in weeklyOrdersSnapshot.docs) {
        final data = doc.data();
        try {
          // FIXED: Properly convert List<dynamic> to List<String>
          final List<String> itemsList;
          if (data['items'] != null) {
            itemsList = (data['items'] as List<dynamic>).map((item) {
              if (item is String) {
                return item;
              } else if (item is Map<String, dynamic> &&
                  item['title'] != null) {
                return item['title'].toString();
              } else {
                return item.toString();
              }
            }).toList();
          } else {
            itemsList = [data['itemTitle']?.toString() ?? 'Unknown Item'];
          }

          final createdAtTimestamp = data['createdAt'] as Timestamp?;
          final date = DateTime.parse(data['date']);

          _orders.add(
            WeeklyOrder(
              id: data['id']?.toString() ?? doc.id,
              date: date,
              itemTitle: data['itemTitle']?.toString() ?? 'Unknown Order',
              price: (data['price'] as num?)?.toDouble() ?? 0.0,
              quantity: (data['quantity'] as num?)?.toInt() ?? 1,
              location: data['location']?.toString() ?? 'Campus Cafe',
              time: data['time']?.toString() ?? '12:00 PM',
              isScheduled: true, // All from weekly_orders are scheduled
              category: data['category']?.toString() ?? 'Mixed',
              day: data['day']?.toString() ?? DateFormat('EEEE').format(date),
              items: itemsList,
              createdAt: createdAtTimestamp?.toDate(),
              mealType: data['mealType']?.toString(),
            ),
          );
        } catch (e) {
          logger.e('Error parsing weekly order data: $e');
        }
      }

      // Process quick orders
      for (var doc in quickOrdersSnapshot.docs) {
        final data = doc.data();
        try {
          // FIXED: Properly convert List<dynamic> to List<String>
          final List<String> itemsList;
          if (data['items'] != null) {
            itemsList = (data['items'] as List<dynamic>).map((item) {
              if (item is String) {
                return item;
              } else if (item is Map<String, dynamic> &&
                  item['title'] != null) {
                return item['title'].toString();
              } else {
                return item.toString();
              }
            }).toList();
          } else {
            itemsList = [data['itemTitle']?.toString() ?? 'Quick Order'];
          }

          final createdAtTimestamp = data['createdAt'] as Timestamp?;
          final date = DateTime.parse(data['date']);

          _orders.add(
            WeeklyOrder(
              id: doc.id,
              date: date,
              itemTitle: _generateItemTitleFromData(data),
              price: (data['totalPrice'] as num?)?.toDouble() ?? 0.0,
              quantity: _calculateTotalQuantity(data),
              location: data['location']?.toString() ?? 'Campus Cafe',
              time: data['time']?.toString() ?? '12:00 PM',
              isScheduled:
                  false, // All from orders with isScheduled=false are quick orders
              category: "Mixed",
              day: DateFormat('EEEE').format(date),
              items: itemsList,
              createdAt: createdAtTimestamp?.toDate(),
            ),
          );
        } catch (e) {
          logger.e('Error parsing quick order data: $e');
        }
      }

      notifyListeners();
    } catch (e) {
      logger.e('Error loading all orders from Firestore: $e');
    }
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
    return "$firstItem +${items.length - 1} more";
  }

  int _calculateTotalQuantity(Map<String, dynamic> data) {
    final items = data['items'] as List<dynamic>?;
    if (items == null) return 1;

    return items.fold(0, (sum, item) => sum + (item['quantity'] as int? ?? 1));
  }

  List<WeeklyOrder> get orders => _orders;

  String _selectedTime = '12:00 PM';
  String _selectedLocation = 'Campus Cafe';

  String get selectedTime => _selectedTime;
  String get selectedLocation => _selectedLocation;

  void setSelectedTime(String time) {
    _selectedTime = time;
    notifyListeners();
  }

  void setSelectedLocation(String location) {
    _selectedLocation = location;
    notifyListeners();
  }

  int get totalItems => _orders.fold(0, (sum, order) => sum + order.quantity);

  double get totalPrice =>
      _orders.fold(0, (sum, order) => sum + order.price * order.quantity);

  // FIXED: Updated to match the new week calculation logic (4 weeks only)
  List<Map<String, dynamic>> get groupedOrderDays {
    final now = DateTime.now();

    // Find the Monday that includes the 1st of the month (same logic as Menu screen)
    final firstDayOfMonth = DateTime(now.year, now.month, 1);
    DateTime firstMonday;

    if (firstDayOfMonth.weekday == DateTime.monday) {
      firstMonday = firstDayOfMonth;
    } else {
      // Go back to find the previous Monday
      firstMonday = firstDayOfMonth.subtract(
        Duration(days: firstDayOfMonth.weekday - DateTime.monday),
      );
    }

    final formatter = DateFormat('EEE, MMM d');

    final Map<String, Map<String, List<WeeklyOrder>>> grouped = {};

    // Include orders from 4 weeks of the current month
    for (var order in _orders.where((order) => order.isScheduled)) {
      // Check if order falls within any of the 4 weeks of the current month
      bool isInCurrentMonthWeeks = false;

      for (int i = 0; i < 4; i++) {
        // Changed from 5 to 4
        final weekStart = firstMonday.add(Duration(days: i * 7));
        final weekEnd = weekStart.add(const Duration(days: 6));

        // Stop if we've moved to the next month and the week doesn't include any current month days
        if (weekStart.month > now.month && i > 0) break;

        // Only include weeks that have at least one day in the current month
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

    final result =
        grouped.entries.map((entry) {
          final date = DateFormat('EEE, MMM d').parse(entry.key);
          return {
            'date': entry.key,
            'dateObj': date,
            'ordersByTime': entry.value,
          };
        }).toList()..sort(
          (a, b) =>
              (a['dateObj'] as DateTime).compareTo(b['dateObj'] as DateTime),
        );

    return result;
  }

  List<WeeklyOrder> getOrdersForDate(DateTime date, {bool? isScheduled}) {
    final formatter = DateFormat('yyyy-MM-dd');
    final targetDate = formatter.format(date);

    return _orders.where((order) {
      final matchesDate = formatter.format(order.date) == targetDate;
      return matchesDate &&
          (isScheduled == null || order.isScheduled == isScheduled);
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
      return; // Exit if no items to update
    }
    final formatter = DateFormat('yyyy-MM-dd');
    final targetDate = formatter.format(date);
    // Remove existing orders for the date and time
    _orders.removeWhere(
      (order) =>
          formatter.format(order.date) == targetDate &&
          order.time == time &&
          order.isScheduled,
    );
    if (kDebugMode) print('Removed existing orders for $targetDate, $time');
    // Add new items as orders
    for (var item in newItems) {
      final orderId = const Uuid().v4();
      _orders.add(
        WeeklyOrder(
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
        ),
      );
      if (kDebugMode) {
        print('Added new order: ${item.item.title} (x${item.quantity})');
      }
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
      logger.e('Error parsing time: $timeStr, $e');
      return 'Unknown';
    }
  }

  void clearOrders() {
    _orders.clear();
    if (kDebugMode) print('Cleared all orders');
    notifyListeners();
  }

  void clearExpiredOrders() {
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month);
    final initialCount = _orders.length;
    _orders.removeWhere((order) => order.date.isBefore(currentMonth));
    if (initialCount > _orders.length && kDebugMode) {
      print('Cleared ${initialCount - _orders.length} expired orders');
    }
  }

  @override
  void notifyListeners() {
    clearExpiredOrders(); // Ensure expired orders are removed on any update
    super.notifyListeners();
  }
}
