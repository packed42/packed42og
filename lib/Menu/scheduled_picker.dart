import 'package:flutter/material.dart';
import '../scaling_utils.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:packed42/domain/models/weekly_order_model.dart';
import 'checkout.dart';
import 'package:packed42/core/date_time_provider.dart';
import 'package:packed42/Menu/cart_models.dart' as menuCart;
import 'menubook.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

const String _kTempStatus = 'temporary';

// ========== OPTIMIZED DATA MANAGER ==========
class _OrderCacheEntry {
  final List<ScheduledDate> orders;
  final DateTime expiresAt;

  const _OrderCacheEntry({required this.orders, required this.expiresAt});

  bool get isValid => DateTime.now().isBefore(expiresAt);
}

class _ScheduleDataManager {
  static final Map<String, _OrderCacheEntry> _cache = {};
  static const Duration _cacheTtl = Duration(minutes: 5);

  static Future<List<ScheduledDate>> loadUserOrders(String userId) async {
    final cacheKey = userId;
    final cached = _cache[cacheKey];

    if (cached != null && cached.isValid) {
      return cached.orders;
    }

    final orders = await _fetchCombinedOrders(userId);
    _cache[cacheKey] = _OrderCacheEntry(
      orders: orders,
      expiresAt: DateTime.now().add(_cacheTtl),
    );
    return orders;
  }

  static Future<List<ScheduledDate>> _fetchCombinedOrders(String userId) async {
    final futures = [
      _fetchOrdersCollection(userId),
      _fetchScheduledOrdersCollection(userId),
    ];

    final results = await Future.wait(futures);
    final combined = [...results[0], ...results[1]];

    return _deduplicateAndSort(combined);
  }

  static Future<List<ScheduledDate>> _fetchOrdersCollection(
    String userId,
  ) async {
    final querySnapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(userId)
        .collection('orders')
        .where('isScheduled', isEqualTo: true)
        .where('status', whereIn: ['pending', 'confirmed', 'preparing'])
        .orderBy('date')
        .get();

    final now = DateTime.now();
    final todayOnly = DateTime(now.year, now.month, now.day);

    return querySnapshot.docs
        .map((doc) => _parseOrderDocument(doc, todayOnly))
        .whereType<ScheduledDate>()
        .toList(growable: false);
  }

  static Future<List<ScheduledDate>> _fetchScheduledOrdersCollection(
    String userId,
  ) async {
    final querySnapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(userId)
        .collection('scheduledOrders')
        .where('status', isNotEqualTo: 'delivered')
        .orderBy('date')
        .get();

    final now = DateTime.now();
    final todayOnly = DateTime(now.year, now.month, now.day);

    return querySnapshot.docs
        .map((doc) => _parseScheduledOrderDocument(doc, todayOnly))
        .whereType<ScheduledDate>()
        .toList(growable: false);
  }

  static ScheduledDate? _parseOrderDocument(
    QueryDocumentSnapshot doc,
    DateTime todayOnly,
  ) {
    try {
      final data = doc.data() as Map<String, dynamic>;
      final date = DateTime.parse(data['date']);

      final dateOnly = DateTime(date.year, date.month, date.day);
      if (dateOnly.isBefore(todayOnly)) return null;

      final time = _parseTime(data['time']);
      final cart = _createCartFromItems(data['items'] ?? []);

      return ScheduledDate(
        date: date,
        time: time,
        location: data['location']?.toString() ?? 'No location',
        mealType: data['mealType']?.toString() ?? 'Lunch',
        isProcessed: data['isProcessed'] ?? false,
        orderId: doc.id,
        cart: cart,
        deliveryStatus: data['status']?.toString() ?? 'pending',
        notes: data['notes']?.toString() ?? '',
      );
    } catch (e) {
      debugPrint('Error parsing order document: $e');
      return null;
    }
  }

  static ScheduledDate? _parseScheduledOrderDocument(
    QueryDocumentSnapshot doc,
    DateTime todayOnly,
  ) {
    try {
      final data = doc.data() as Map<String, dynamic>;
      if (data['status'] == 'temporary') return null;

      final date = DateTime.parse(data['date']);

      final dateOnly = DateTime(date.year, date.month, date.day);
      if (dateOnly.isBefore(todayOnly)) return null;

      final time = _parseTime(data['time']);
      final cart = _createCartFromItems(data['items'] ?? []);

      return ScheduledDate(
        date: date,
        time: time,
        location: data['location']?.toString() ?? 'No location',
        mealType: data['mealType']?.toString() ?? 'Lunch',
        isProcessed: data['isProcessed'] ?? false,
        orderId: doc.id,
        cart: cart,
        deliveryStatus: data['orderStatus']?.toString() ?? 'scheduled',
        notes: data['notes']?.toString() ?? '',
      );
    } catch (e) {
      debugPrint('Error parsing scheduled order document: $e');
      return null;
    }
  }

  static TimeOfDay _parseTime(String timeString) {
    final timeFormat = DateFormat.jm();
    final dateTime = timeFormat.parse(timeString);
    return TimeOfDay.fromDateTime(dateTime);
  }

  static menuCart.CartModel _createCartFromItems(List<dynamic> itemsData) {
    final cart = menuCart.CartModel();

    for (final itemData in itemsData) {
      try {
        final menuItem = MenuItem(
          title: itemData['title']?.toString() ?? 'Unknown Item',
          price: (itemData['price'] ?? 0).toDouble(),
          calories: (itemData['calories'] ?? 0).toDouble(),
          protein: (itemData['protein'] ?? 0).toDouble(),
          carbs: (itemData['carbs'] ?? 0).toDouble(),
          fats: (itemData['fats'] ?? 0).toDouble(),
          category: itemData['category']?.toString() ?? 'Meals',
          icon: Icons.restaurant,
        );

        final quantity = ((itemData['quantity'] ?? 1) as num).toInt();
        for (int i = 0; i < quantity; i++) {
          cart.addItem(menuItem);
        }
      } catch (e) {
        debugPrint('Error adding item to cart: $e');
      }
    }

    return cart;
  }

  static List<ScheduledDate> _deduplicateAndSort(List<ScheduledDate> orders) {
    final seen = <String>{};
    final uniqueOrders = orders
        .where((order) {
          if (order.orderId == null || seen.contains(order.orderId)) {
            return false;
          }
          seen.add(order.orderId!);
          return true;
        })
        .toList(growable: false);

    uniqueOrders.sort((a, b) {
      final dateCompare = a.date.compareTo(b.date);
      if (dateCompare != 0) return dateCompare;

      final aMinutes = a.time.hour * 60 + a.time.minute;
      final bMinutes = b.time.hour * 60 + b.time.minute;
      return aMinutes.compareTo(bMinutes);
    });

    return uniqueOrders;
  }
}

// ========== OPTIMIZED FIREBASE OPERATIONS ==========
class _FirebaseOptimizer {
  static Future<void> batchUpdateOrders(
    String userId,
    List<ScheduledDate> updates,
  ) async {
    if (updates.isEmpty) return;

    final batch = FirebaseFirestore.instance.batch();
    final timestamp = FieldValue.serverTimestamp();

    for (final update in updates) {
      if (update.orderId == null) continue;

      final updateData = _createUpdateData(update, timestamp);

      final docs = [
        FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('orders')
            .doc(update.orderId),
        FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('scheduledOrders')
            .doc(update.orderId),
      ];

      for (final doc in docs) {
        batch.update(doc, updateData);
      }
    }

    await batch.commit();
  }

  static Map<String, dynamic> _createUpdateData(
    ScheduledDate scheduledDate,
    FieldValue timestamp,
  ) {
    final cart = scheduledDate.cart;
    return {
      'time': _formatTimeOfDay(scheduledDate.time),
      'location': scheduledDate.location,
      'mealType': scheduledDate.mealType,
      'items': cart != null ? _serializeCartItemsOptimized(cart) : [],
      'totalItems': cart?.totalItems ?? 0,
      'totalPrice': cart?.totalPrice ?? 0.0,
      'updatedAt': timestamp,
      'notes': scheduledDate.notes,
    };
  }

  static List<Map<String, dynamic>> _serializeCartItemsOptimized(
    menuCart.CartModel cart,
  ) {
    return cart.items
        .map((cartItem) {
          return {
            'title': cartItem.item.title,
            'quantity': cartItem.quantity,
            'price': cartItem.item.price,
            'totalPrice': cartItem.totalPrice,
            'category': cartItem.item.category,
          };
        })
        .toList(growable: false);
  }

  static String _formatTimeOfDay(TimeOfDay tod) {
    final now = DateTime.now();
    final dt = DateTime(now.year, now.month, now.day, tod.hour, tod.minute);
    return DateFormat.jm().format(dt);
  }

  static Future<void> cleanupTemporaryOrders(
    String userId,
    Set<String> currentSessionOrderIds,
  ) async {
    try {
      final oneHourAgo = DateTime.now().subtract(const Duration(hours: 1));

      await Future.wait([
        _cleanupCollection(
          'scheduledOrders',
          userId,
          currentSessionOrderIds,
          oneHourAgo,
        ),
        _cleanupUserCollection(userId, currentSessionOrderIds, oneHourAgo),
      ]);
    } catch (e) {
      debugPrint('Error cleaning up temporary orders: $e');
    }
  }

  static Future<void> _cleanupCollection(
    String collection,
    String userId,
    Set<String> currentSessionOrderIds,
    DateTime oneHourAgo,
  ) async {
    final query = await FirebaseFirestore.instance
        .collection(collection)
        .where('userId', isEqualTo: userId)
        .where('status', isEqualTo: 'temporary')
        .get();

    final batch = FirebaseFirestore.instance.batch();
    int deleteCount = 0;

    for (final doc in query.docs) {
      if (currentSessionOrderIds.contains(doc.id)) continue;

      final createdAt = doc.data()['createdAt'] as Timestamp?;
      if (createdAt == null || createdAt.toDate().isBefore(oneHourAgo)) {
        batch.delete(doc.reference);
        deleteCount++;
      }
    }

    if (deleteCount > 0) {
      await batch.commit();
    }
  }

  static Future<void> _cleanupUserCollection(
    String userId,
    Set<String> currentSessionOrderIds,
    DateTime oneHourAgo,
  ) async {
    final query = await FirebaseFirestore.instance
        .collection('users')
        .doc(userId)
        .collection('scheduledOrders')
        .where('status', isEqualTo: 'temporary')
        .get();

    final batch = FirebaseFirestore.instance.batch();
    int deleteCount = 0;

    for (final doc in query.docs) {
      if (currentSessionOrderIds.contains(doc.id)) continue;

      final createdAt = doc.data()['createdAt'] as Timestamp?;
      if (createdAt == null || createdAt.toDate().isBefore(oneHourAgo)) {
        batch.delete(doc.reference);
        deleteCount++;
      }
    }

    if (deleteCount > 0) {
      await batch.commit();
    }
  }
}

// ========== OPTIMIZED TEMPORARY CART MODEL ==========
class _TemporaryCartModel {
  final menuCart.CartModel originalCart;
  late final menuCart.CartModel temporaryCart;

  _TemporaryCartModel(this.originalCart) {
    temporaryCart = menuCart.CartModel();
    _copyItems();
  }

  void _copyItems() {
    for (var item in originalCart.items) {
      temporaryCart.addItem(item.item);
    }
  }

  void applyChanges() {
    originalCart.clearCart();
    for (var item in temporaryCart.items) {
      originalCart.addItem(item.item);
    }
  }
}

// ========== SCHEDULED DATE MODEL ==========
class ScheduledDate {
  final DateTime date;
  final TimeOfDay time;
  final String location;
  final String mealType;
  final bool isProcessed;
  final String? orderId;
  final List<Map<String, dynamic>>? orderItems;
  final menuCart.CartModel? cart;
  final String deliveryStatus;
  final String notes;

  const ScheduledDate({
    required this.date,
    required this.time,
    required this.location,
    required this.mealType,
    this.isProcessed = false,
    this.orderId,
    this.orderItems,
    this.cart,
    this.deliveryStatus = 'scheduled',
    this.notes = '',
  });

  ScheduledDate copyWith({
    DateTime? date,
    TimeOfDay? time,
    String? location,
    String? mealType,
    bool? isProcessed,
    String? orderId,
    List<Map<String, dynamic>>? orderItems,
    menuCart.CartModel? cart,
    String? deliveryStatus,
    String? notes,
  }) {
    return ScheduledDate(
      date: date ?? this.date,
      time: time ?? this.time,
      location: location ?? this.location,
      mealType: mealType ?? this.mealType,
      isProcessed: isProcessed ?? this.isProcessed,
      orderId: orderId ?? this.orderId,
      orderItems: orderItems ?? this.orderItems,
      cart: cart ?? this.cart,
      deliveryStatus: deliveryStatus ?? this.deliveryStatus,
      notes: notes ?? this.notes,
    );
  }
}

// ========== OPTIMIZED WIDGETS ==========
class _DateItemWidget extends StatelessWidget {
  const _DateItemWidget({
    required this.date,
    required this.isSelected,
    required this.hasOrders,
    required this.isPast,
    required this.orderCount,
    required this.onTap,
    this.isPresetApplied = false,
  });

  final DateTime date;
  final bool isSelected;
  final bool hasOrders;
  final bool isPast;
  final int orderCount;
  final VoidCallback onTap;
  final bool isPresetApplied;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isPast ? null : onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 70,
          padding: const EdgeInsets.all(8),
          decoration: _buildDecoration(),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(DateFormat('EEE').format(date), style: _buildDayTextStyle()),
              const SizedBox(height: 4),
              Text(DateFormat('d').format(date), style: _buildDateTextStyle()),
              if (isPresetApplied)
                const Icon(Icons.bookmark, size: 10, color: Colors.white)
              else if (hasOrders)
                _buildOrderIndicator(),
            ],
          ),
        ),
      ),
    );
  }

  BoxDecoration _buildDecoration() {
    return BoxDecoration(
      color: _getDateItemColor(),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(
        color: _getDateItemBorderColor(),
        width: isPresetApplied ? 2 : 1,
      ),
    );
  }

  Color _getDateItemColor() {
    if (isPresetApplied) return const Color(0xFFFF7B39);
    if (isSelected) return const Color(0xFFFF7B39);
    if (hasOrders) return const Color(0xFF556B2F);
    if (isPast) return Colors.grey[200]!;
    return Colors.white;
  }

  Color _getDateItemBorderColor() {
    if (isPresetApplied) return const Color(0xFFFF7B39);
    if (isSelected) return const Color(0xFFFF7B39);
    if (hasOrders) return const Color(0xFF556B2F);
    return Colors.grey[300]!;
  }

  TextStyle _buildDayTextStyle() {
    final color = isSelected || hasOrders
        ? Colors.white
        : (isPast ? Colors.grey[500] : Colors.black);
    return GoogleFonts.poppins(
      fontSize: 10,
      fontWeight: FontWeight.w600,
      color: color,
    );
  }

  TextStyle _buildDateTextStyle() {
    final color = isSelected || hasOrders
        ? Colors.white
        : (isPast ? Colors.grey[500] : Colors.black);
    return GoogleFonts.poppins(
      fontSize: 16,
      fontWeight: FontWeight.bold,
      color: color,
    );
  }

  Widget _buildOrderIndicator() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '$orderCount',
        style: GoogleFonts.poppins(
          fontSize: 8,
          fontWeight: FontWeight.bold,
          color: const Color(0xFF556B2F),
        ),
      ),
    );
  }
}

class _ScheduleCardWidget extends StatelessWidget {
  const _ScheduleCardWidget({required this.child, required this.animation});

  final Widget child;
  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 5),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey[300]!),
            boxShadow: [
              BoxShadow(
                color: Colors.grey.withOpacity(0.1),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: SizeTransition(sizeFactor: animation, child: child),
        );
      },
    );
  }
}

// ========== OPTIMIZED LIST EXTENSIONS ==========
extension ScheduledDateListExtensions on List<ScheduledDate> {
  List<ScheduledDate> getActiveOrders() {
    return where((order) {
      final isNotTemporary = order.deliveryStatus != _kTempStatus;
      final notDelivered = ![
        'delivered',
        'completed',
        'cancelled',
      ].contains(order.deliveryStatus.toLowerCase());
      final hasCart = order.cart?.items.isNotEmpty ?? false;
      final notPast = !order.date.isBefore(
        DateTime.now().subtract(const Duration(days: 1)),
      );

      return isNotTemporary && notDelivered && hasCart && notPast;
    }).toList(growable: false);
  }

  void sortByDateTime() {
    sort((a, b) {
      final dateCompare = a.date.compareTo(b.date);
      if (dateCompare != 0) return dateCompare;

      final aMinutes = a.time.hour * 60 + a.time.minute;
      final bMinutes = b.time.hour * 60 + b.time.minute;
      return aMinutes.compareTo(bMinutes);
    });
  }

  double calculateTotalPrice() {
    return fold(0.0, (total, scheduledDate) {
      return total + (scheduledDate.cart?.totalPrice ?? 0.0);
    });
  }

  int calculateTotalItems() {
    return fold(0, (total, scheduledDate) {
      return total + (scheduledDate.cart?.totalItems ?? 0);
    });
  }
}

// ========== MAIN SCHEDULE PICKER WIDGET ==========
class SchedulePicker extends StatefulWidget {
  final DateTimeProvider? dateTimeProvider;
  final String? userId;

  const SchedulePicker({super.key, this.dateTimeProvider, this.userId});

  @override
  State<SchedulePicker> createState() => _SchedulePickerState();
}

class _SchedulePickerState extends State<SchedulePicker>
    with TickerProviderStateMixin {
  // Consolidated state
  final List<ScheduledDate> _scheduledDates = [];
  final Map<String, ScheduledDate> _existingOrders = {};
  List<OrderPattern> _userPresets = []; // Add this line

  // UI state
  ScheduledDate? _currentlyConfiguringDate;
  DateTime? _selectedDateForHighlight;
  bool _isExpanded = false;
  bool _hasSeenGuide = false;
  bool _isPresetMode = false;
  bool _isManualMode = false;
  String _presetLocationDraft = '';
  String _presetNoteDraft = '';

  // Simplified animations
  late final AnimationController _expandController;
  late final Animation<double> _expandAnimation;

  // Meal times constant
  static final Map<String, Map<String, TimeOfDay>> _mealTimes = {
    'Breakfast': {
      'start': const TimeOfDay(hour: 6, minute: 0),
      'end': const TimeOfDay(hour: 10, minute: 59),
    },
    'Lunch': {
      'start': const TimeOfDay(hour: 11, minute: 0),
      'end': const TimeOfDay(hour: 16, minute: 59),
    },
    'Dinner': {
      'start': const TimeOfDay(hour: 17, minute: 0),
      'end': const TimeOfDay(hour: 22, minute: 0),
    },
  };
  // Active preset for seamless multi-day scheduling
  OrderPattern? _activePreset;

  @override
  void initState() {
    super.initState();
    _initializeOptimizedAnimations();
    _loadInitialData();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowGuide());
  }

  void _maybeShowGuide() {
    if (_hasSeenGuide) return;
    _showModeGuide();
  }

  void _initializeOptimizedAnimations() {
    _expandController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _expandAnimation = CurvedAnimation(
      parent: _expandController,
      curve: Curves.easeInOut,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _expandController.forward();
    });
  }

  // Update the _loadInitialData method:
  void _loadInitialData() async {
    await Future.wait([
      _loadExistingOrders(),
      _cleanupTemporaryOrders(),
      _checkFirestoreAccess(),
      _loadUserPresets(), // Add this line
    ]);
  }

  Future<void> _loadExistingOrders() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      final loadedOrders = await _ScheduleDataManager.loadUserOrders(user.uid);

      if (mounted) {
        setState(() {
          _existingOrders.clear();
          for (final order in loadedOrders) {
            if (order.orderId != null) {
              _existingOrders[order.orderId!] = order;
            }
          }
        });
      }
    } catch (e) {
      debugPrint('Error loading orders: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error loading orders: $e'),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  Future<void> _cleanupTemporaryOrders() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final currentSessionOrderIds = _scheduledDates
        .map((sd) => sd.orderId)
        .whereType<String>()
        .toSet();

    await _FirebaseOptimizer.cleanupTemporaryOrders(
      user.uid,
      currentSessionOrderIds,
    );
  }

  Future<void> _checkFirestoreAccess() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('scheduledOrders')
          .limit(1)
          .get();

      debugPrint('✅ Firestore access confirmed');
    } catch (e) {
      debugPrint('❌ Firestore access error: $e');
    }
  }

  // ========== OPTIMIZED BUILD METHODS ==========
  @override
  Widget build(BuildContext context) {
    ScalingUtils.initializeWithContext(context);

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: _buildOptimizedAppBar(),
      floatingActionButton: _buildFloatingActionButton(),
      body: _buildOptimizedBody(),
    );
  }

  PreferredSizeWidget _buildOptimizedAppBar() {
    return AppBar(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      iconTheme: const IconThemeData(color: Colors.black),
      title: Text(
        'Schedule Order',
        style: GoogleFonts.poppins(
          fontSize: ScalingUtils.getResponsiveFontSize(24.0),
          fontWeight: FontWeight.w600,
          color: Colors.black,
        ),
      ),
      actions: [
        if (_scheduledDates.isNotEmpty)
          IconButton(
            icon: Icon(
              Icons.delete_outline,
              size: ScalingUtils.getResponsiveDimension(24),
            ),
            onPressed: _clearAllSelections,
            tooltip: 'Clear all selections',
          ),
      ],
    );
  }

  Widget _buildFloatingActionButton() {
    return FloatingActionButton(
      onPressed: _manualReload,
      child: Icon(Icons.refresh, size: ScalingUtils.getResponsiveDimension(24)),
    );
  }

  Widget _buildOptimizedBody() {
    return SafeArea(
      child: Column(
        children: [
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: ScalingUtils.getResponsiveDimension(24),
                vertical: ScalingUtils.getResponsiveDimension(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(),
                  const SizedBox(height: 12),
                  Expanded(child: _buildContent()),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Text(
      'Select Dates',
      style: GoogleFonts.poppins(
        fontSize: ScalingUtils.getResponsiveFontSize(20.0),
        fontWeight: FontWeight.w600,
      ),
    );
  }

  // In the _buildContent method, add the presets section:
  Widget _buildContent() {
    return Consumer2<DateTimeProvider, WeeklyOrderModel>(
      builder: (context, dateTimeProvider, weeklyOrders, child) {
        final now = dateTimeProvider.localNow;
        final currentWeek = _getWeekDates(now);
        final nextWeek = _getWeekDates(now.add(const Duration(days: 7)));
        final allActiveOrders = _getAllActiveOrders();

        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildModeGuideBanner(),
              _buildActivePresetBanner(),
              _buildPresetsSection(),
              _buildDatePickerSection(currentWeek, nextWeek, weeklyOrders, now),
              const SizedBox(height: 16),
              _buildStateChangingCard(weeklyOrders, allActiveOrders),
            ],
          ),
        );
      },
    );
  }

  Widget _buildModeGuideBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.blueGrey[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blueGrey[100]!),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, color: Colors.blueGrey[700], size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isPresetMode
                      ? 'Preset mode: pick a preset, then tap future dates.'
                      : _isManualMode
                      ? 'Manual mode: tap a future date to configure.'
                      : 'Choose how you want to schedule orders.',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.blueGrey[800],
                  ),
                ),
                Text(
                  'Use presets for quick repeat orders or manual mode for one-offs. Same-day scheduling is disabled.',
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: Colors.blueGrey[600],
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: _showModeGuide,
            child: const Text('Choose mode'),
          ),
        ],
      ),
    );
  }

  Widget _buildDatePickerSection(
    List<DateTime> currentWeek,
    List<DateTime> nextWeek,
    WeeklyOrderModel weeklyOrders,
    DateTime now,
  ) {
    return Column(
      children: [
        _buildCompactDatePicker(currentWeek, 'This Week', weeklyOrders, now),
        const SizedBox(height: 16),
        _buildCompactDatePicker(nextWeek, 'Next Week', weeklyOrders, now),
      ],
    );
  }

  Widget _buildCompactDatePicker(
    List<DateTime> dates,
    String title,
    WeeklyOrderModel weeklyOrders,
    DateTime now,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey[300]!),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          _buildDatePickerHeader(title, dates.first, dates.last),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: dates.map((date) {
                return _buildOptimizedDateItem(date, weeklyOrders, now);
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDatePickerHeader(
    String title,
    DateTime firstDate,
    DateTime lastDate,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.grey[200]!)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: GoogleFonts.poppins(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            '${DateFormat('MMM d').format(firstDate)} - ${DateFormat('MMM d').format(lastDate)}',
            style: GoogleFonts.poppins(fontSize: 14, color: Colors.grey[600]),
          ),
        ],
      ),
    );
  }

  Widget _buildOptimizedDateItem(
    DateTime date,
    WeeklyOrderModel weeklyOrders,
    DateTime now,
  ) {
    final hasScheduledDates = _hasScheduledDatesOnDate(date);
    final scheduledDatesOnThisDay = _getScheduledDatesOnDate(date);
    final isHighlighted = _isDateHighlighted(date);
    final isPast = _isDatePast(date, now);

    // Check if the active preset is already applied on this date
    final isPresetApplied =
        _activePreset != null &&
        scheduledDatesOnThisDay.any(
          (s) =>
              s.time.hour == _activePreset!.time.hour &&
              s.time.minute == _activePreset!.time.minute &&
              s.mealType == _activePreset!.mealType,
        );

    return _DateItemWidget(
      date: date,
      isSelected: isHighlighted,
      hasOrders: hasScheduledDates,
      isPast: isPast,
      orderCount: scheduledDatesOnThisDay.length,
      isPresetApplied: isPresetApplied,
      onTap: () => _handleDateSelection(date, scheduledDatesOnThisDay),
    );
  }

  Widget _buildStateChangingCard(
    WeeklyOrderModel weeklyOrders,
    List<ScheduledDate> allActiveOrders,
  ) {
    _managePromptState(allActiveOrders);

    return _ScheduleCardWidget(
      animation: _expandAnimation,
      child: Column(
        children: [
          _buildMainContent(weeklyOrders, allActiveOrders),
          _buildActiveOrdersSummary(allActiveOrders),
        ],
      ),
    );
  }

  void _managePromptState(List<ScheduledDate> allActiveOrders) {}

  Widget _buildMainContent(
    WeeklyOrderModel weeklyOrders,
    List<ScheduledDate> allActiveOrders,
  ) {
    if (_currentlyConfiguringDate != null) {
      return _buildConfigurationContent(weeklyOrders);
    } else if (_scheduledDates.isNotEmpty) {
      return _buildSelectionSummaryContent(weeklyOrders, allActiveOrders);
    } else {
      return const SizedBox.shrink();
    }
  }

  void _showCreatePresetFromCurrent() {
    _showPresetCreatorSheet();
  }

  Widget _buildSelectionSummaryContent(
    WeeklyOrderModel weeklyOrders,
    List<ScheduledDate> allActiveOrders,
  ) {
    final displayDates = _scheduledDates;
    final accumulatedTotal = displayDates.calculateTotalPrice();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSelectionSummaryHeader(),
        const SizedBox(height: 16),
        _buildSelectedDatesList(displayDates),
        if (displayDates.length > 1) ...[
          const SizedBox(height: 12),
          _buildTotalSummary(displayDates.length, accumulatedTotal),
        ],
        const SizedBox(height: 16),
        _buildActionButtons(displayDates),
      ],
    );
  }

  Widget _buildSelectionSummaryHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Schedule New Order',
          style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Text(
          'Tap on any date to configure delivery time, location, and items',
          style: GoogleFonts.poppins(fontSize: 14, color: Colors.grey[600]),
        ),
      ],
    );
  }

  Widget _buildSelectedDatesList(List<ScheduledDate> displayDates) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Selected Dates (${displayDates.length})',
          style: GoogleFonts.poppins(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: Colors.grey[600],
          ),
        ),
        const SizedBox(height: 8),
        ...displayDates.map(_buildSelectedDateItem),
      ],
    );
  }

  Widget _buildSelectedDateItem(ScheduledDate scheduledDate) {
    final dateTotal = scheduledDate.cart?.totalPrice ?? 0.0;
    final itemCount = scheduledDate.cart?.totalItems ?? 0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(Icons.calendar_today, size: 16, color: Colors.grey[600]),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${DateFormat('EEE, MMM d').format(scheduledDate.date)} • ${_formatTimeOfDay(scheduledDate.time)}',
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    color: Colors.grey[700],
                  ),
                ),
                Text(
                  '$itemCount items',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: Colors.grey[500],
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'BND ${dateTotal.toStringAsFixed(2)}',
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFFFF7B39),
                ),
              ),
              GestureDetector(
                onTap: () => _editScheduledDate(scheduledDate),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF863A),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Edit Items',
                    style: GoogleFonts.poppins(
                      fontSize: 10,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTotalSummary(int dateCount, double total) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8F5),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFFF7B39).withOpacity(0.3)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Total for $dateCount dates:',
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFFFF7B39),
                ),
              ),
              Text(
                '${_scheduledDates.calculateTotalItems()} total items',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  color: const Color(0xFFFF7B39),
                ),
              ),
            ],
          ),
          Text(
            'BND ${total.toStringAsFixed(2)}',
            style: GoogleFonts.poppins(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: const Color(0xFFFF7B39),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons(List<ScheduledDate> displayDates) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _buildDateCountInfo(displayDates.length),
        _buildProceedButton(displayDates.isNotEmpty),
      ],
    );
  }

  Widget _buildDateCountInfo(int dateCount) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Total Dates',
          style: GoogleFonts.poppins(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: Colors.grey[600],
          ),
        ),
        Text(
          '$dateCount dates',
          style: GoogleFonts.poppins(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: const Color(0xFFFF7B39),
          ),
        ),
        Text(
          '${_scheduledDates.calculateTotalItems()} items',
          style: GoogleFonts.poppins(fontSize: 12, color: Colors.grey[600]),
        ),
      ],
    );
  }

  Widget _buildProceedButton(bool enabled) {
    return ElevatedButton(
      onPressed: enabled ? _proceedToCheckout : null,
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFFFF7B39),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: Text(
        'Proceed to Checkout',
        style: GoogleFonts.poppins(
          fontWeight: FontWeight.w500,
          color: Colors.white,
          fontSize: 14,
        ),
      ),
    );
  }

  Widget _buildActiveOrdersSummary(List<ScheduledDate> activeOrders) {
    if (activeOrders.isEmpty) {
      return _buildEmptyOrdersMessage();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildActiveOrdersHeader(activeOrders.length),
        Container(height: 1, color: const Color(0xFFDFDFDF)),
        const SizedBox(height: 4),
        _buildOrdersList(activeOrders),
      ],
    );
  }

  Widget _buildEmptyOrdersMessage() {
    return Container(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Active Scheduled Orders (0)',
            style: GoogleFonts.poppins(
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey[50],
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: Colors.grey[600], size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'No active scheduled orders found',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: Colors.grey[600],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveOrdersHeader(int orderCount) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          'Active Scheduled Orders ($orderCount)',
          style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w500),
        ),
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.refresh, size: 18),
              onPressed: _loadExistingOrders,
              tooltip: 'Refresh orders',
            ),
            IconButton(
              icon: Icon(
                _isExpanded ? Icons.expand_less : Icons.expand_more,
                size: 20,
              ),
              onPressed: () {
                setState(() {
                  _isExpanded = !_isExpanded;
                });
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildOrdersList(List<ScheduledDate> activeOrders) {
    final ordersToShow = _isExpanded
        ? activeOrders
        : activeOrders.take(2).toList();

    return Column(
      children: [
        ...ordersToShow.map((scheduledDate) => _buildOrderItem(scheduledDate)),
        if (!_isExpanded && activeOrders.length > 2)
          Text(
            '+ ${activeOrders.length - 2} more orders',
            style: GoogleFonts.poppins(
              fontSize: 12,
              color: Colors.grey[500],
              fontStyle: FontStyle.italic,
            ),
          ),
      ],
    );
  }

  Widget _buildOrderItem(ScheduledDate scheduledDate) {
    final isProcessed = scheduledDate.isProcessed;
    final cart = scheduledDate.cart;

    return GestureDetector(
      onTap: isProcessed ? null : () => _editScheduledDate(scheduledDate),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isProcessed ? Colors.blue[50] : Colors.green[50],
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isProcessed ? Colors.blue[200]! : Colors.green[200]!,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildOrderHeader(scheduledDate, isProcessed),
            const SizedBox(height: 4),
            _buildOrderDetailsRow(scheduledDate),
            if (scheduledDate.location.isNotEmpty) ...[
              const SizedBox(height: 4),
              _buildLocationRow(scheduledDate.location),
            ],
            if (cart != null && cart.items.isNotEmpty) ...[
              const SizedBox(height: 8),
              _buildOrderContents(cart),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildOrderHeader(ScheduledDate scheduledDate, bool isProcessed) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            DateFormat('EEE, MMM d, yyyy').format(scheduledDate.date),
            style: GoogleFonts.poppins(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Colors.green[800],
            ),
          ),
        ),
        if (isProcessed)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.blue[100],
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'Processed',
              style: GoogleFonts.poppins(
                fontSize: 10,
                fontWeight: FontWeight.w500,
                color: Colors.blue[800],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildOrderDetailsRow(ScheduledDate scheduledDate) {
    return Row(
      children: [
        _buildDetailIcon(
          Icons.access_time,
          _formatTimeOfDay(scheduledDate.time),
        ),
        const SizedBox(width: 12),
        _buildDetailIcon(Icons.restaurant, scheduledDate.mealType),
      ],
    );
  }

  Widget _buildDetailIcon(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: Colors.green[700]),
        const SizedBox(width: 4),
        Text(
          text,
          style: GoogleFonts.poppins(fontSize: 12, color: Colors.green[700]),
        ),
      ],
    );
  }

  Widget _buildLocationRow(String location) {
    return Row(
      children: [
        Icon(Icons.location_on, size: 12, color: Colors.green[700]),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            location,
            style: GoogleFonts.poppins(fontSize: 12, color: Colors.green[700]),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildOrderContents(menuCart.CartModel cart) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Order Contents:',
          style: GoogleFonts.poppins(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Colors.green[800],
          ),
        ),
        ...cart.items.map(_buildOrderItemRow),
        const SizedBox(height: 4),
        Text(
          'Total: BND ${cart.totalPrice.toStringAsFixed(2)} • ${cart.totalItems} items',
          style: GoogleFonts.poppins(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: Colors.green[800],
          ),
        ),
      ],
    );
  }

  Widget _buildOrderItemRow(menuCart.CartItem cartItem) {
    final itemTotal = (cartItem.quantity * cartItem.item.price).toStringAsFixed(
      2,
    );
    return Padding(
      padding: const EdgeInsets.only(left: 8, top: 4),
      child: Text(
        '• ${cartItem.quantity}x ${cartItem.item.title} - BND $itemTotal',
        style: GoogleFonts.poppins(fontSize: 11, color: Colors.green[700]),
      ),
    );
  }

  // ========== CONFIGURATION CONTENT ==========
  Widget _buildConfigurationContent(WeeklyOrderModel weeklyOrders) {
    final scheduledDate = _currentlyConfiguringDate!;
    final cart = scheduledDate.cart ?? menuCart.CartModel();
    final isEditing = _scheduledDates.any(
      (sd) =>
          sd.date.year == scheduledDate.date.year &&
          sd.date.month == scheduledDate.date.month &&
          sd.date.day == scheduledDate.date.day,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildConfigHeader(isEditing),
        const SizedBox(height: 16),
        _buildCartSection(cart, scheduledDate),
        const SizedBox(height: 16),
        _buildTimeSection(scheduledDate),
        const SizedBox(height: 16),
        _buildLocationSection(scheduledDate),
        const SizedBox(height: 20),
        _buildConfigActions(scheduledDate, cart),
      ],
    );
  }

  Widget _buildConfigHeader(bool isEditing) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isEditing ? 'Edit Scheduled Order' : 'Schedule Order',
              style: GoogleFonts.poppins(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              DateFormat(
                'EEE, MMM d, yyyy',
              ).format(_currentlyConfiguringDate!.date),
              style: GoogleFonts.poppins(fontSize: 14, color: Colors.grey[600]),
            ),
          ],
        ),
        IconButton(
          icon: const Icon(Icons.close),
          onPressed: _onCloseButtonPressed,
        ),
      ],
    );
  }

  Widget _buildCartSection(
    menuCart.CartModel cart,
    ScheduledDate scheduledDate,
  ) {
    if (cart.items.isEmpty) {
      return _buildEmptyCartMessage(scheduledDate);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Current Order Items',
          style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Column(
          children: cart.items
              .map((item) => _buildCartItemRow(cart, item))
              .toList(),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Total Items: ${cart.totalItems}',
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            ElevatedButton.icon(
              onPressed: () => _showSimplifiedMenuForEditing(scheduledDate),
              icon: const Icon(
                Icons.notes_sharp,
                size: 16,
                color: Colors.white,
              ),
              label: const Text(
                'Edit Items',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF8239),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildEmptyCartMessage(ScheduledDate scheduledDate) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.orange[50],
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.orange[100]!),
      ),
      child: Row(
        children: [
          Icon(
            Icons.shopping_cart_outlined,
            size: 24,
            color: Colors.orange[600],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your cart is empty',
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.orange[800],
                  ),
                ),
                Text(
                  'Add items to your cart before scheduling',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: Colors.orange[700],
                  ),
                ),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: () => _showSimplifiedMenuForEditing(scheduledDate),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange[600],
            ),
            child: const Text(
              'Add Items',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeSection(ScheduledDate scheduledDate) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Time',
          style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        _buildMealTypeChips(scheduledDate),
        const SizedBox(height: 16),
        if (scheduledDate.mealType.isNotEmpty)
          _buildTimeSlotsSection(scheduledDate),
      ],
    );
  }

  Widget _buildMealTypeChips(ScheduledDate scheduledDate) {
    return Wrap(
      spacing: 10,
      children: _mealTimes.keys.map((mealType) {
        final isAvailable = _getAvailableMealTypes(
          scheduledDate.date,
        ).contains(mealType);
        final availableSlots = _getAvailableTimeSlots(
          scheduledDate.date,
          mealType,
        );
        final hasAvailableSlots = availableSlots.isNotEmpty;

        return ChoiceChip(
          label: Text(mealType + (hasAvailableSlots ? '' : ' (Full)')),
          backgroundColor: Colors.white,
          selected: scheduledDate.mealType == mealType,
          onSelected: (isAvailable && hasAvailableSlots)
              ? (selected) => _onMealTypeSelected(
                  selected,
                  mealType,
                  scheduledDate,
                  availableSlots,
                )
              : null,
          selectedColor: hasAvailableSlots
              ? const Color(0xFFFF7B39)
              : Colors.grey[400],
          labelStyle: GoogleFonts.poppins(
            color: (isAvailable && hasAvailableSlots)
                ? (scheduledDate.mealType == mealType
                      ? Colors.white
                      : Colors.black)
                : Colors.grey[500],
          ),
        );
      }).toList(),
    );
  }

  void _onMealTypeSelected(
    bool selected,
    String mealType,
    ScheduledDate scheduledDate,
    List<TimeOfDay> availableSlots,
  ) {
    setState(() {
      if (selected) {
        final firstAvailableTime = availableSlots.first;
        _currentlyConfiguringDate = scheduledDate.copyWith(
          mealType: mealType,
          time: firstAvailableTime,
        );
      } else {
        _currentlyConfiguringDate = scheduledDate.copyWith(
          mealType: '',
          time: const TimeOfDay(hour: 12, minute: 0),
        );
      }
    });
  }

  Widget _buildTimeSlotsSection(ScheduledDate scheduledDate) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Exact Time',
          style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        const Text(
          'Available Time Slots:',
          style: TextStyle(color: Colors.grey),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _getAvailableTimeSlots(
            scheduledDate.date,
            scheduledDate.mealType,
          ).map((slot) => _buildTimeSlotChip(slot, scheduledDate)).toList(),
        ),
        const SizedBox(height: 12),
        _buildTimePickerButton(scheduledDate),
      ],
    );
  }

  Widget _buildTimeSlotChip(TimeOfDay slot, ScheduledDate scheduledDate) {
    final isSelected =
        scheduledDate.time.hour == slot.hour &&
        scheduledDate.time.minute == slot.minute;

    return ChoiceChip(
      label: Text(_formatTimeOfDay(slot)),
      selected: isSelected,
      onSelected: (selected) {
        if (selected) {
          setState(() {
            _currentlyConfiguringDate = scheduledDate.copyWith(time: slot);
          });
        }
      },
      selectedColor: const Color(0xFFFF7B39),
      backgroundColor: Colors.grey[100],
      labelStyle: GoogleFonts.poppins(
        color: isSelected ? Colors.white : Colors.black,
      ),
    );
  }

  Widget _buildTimePickerButton(ScheduledDate scheduledDate) {
    return InkWell(
      onTap: _selectExactTime,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          border: Border.all(
            color: _hasTimeConflict(scheduledDate)
                ? Colors.red
                : Colors.grey[300]!,
          ),
          borderRadius: BorderRadius.circular(10),
          color: _hasTimeConflict(scheduledDate)
              ? Colors.red[50]
              : Colors.white,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _formatTimeOfDay(scheduledDate.time),
                  style: GoogleFonts.poppins(
                    color: _hasTimeConflict(scheduledDate)
                        ? Colors.red
                        : Colors.black,
                  ),
                ),
                if (_hasTimeConflict(scheduledDate))
                  const Text(
                    'Time conflict with existing order',
                    style: TextStyle(color: Colors.red, fontSize: 10),
                  ),
              ],
            ),
            Icon(
              Icons.access_time,
              color: _hasTimeConflict(scheduledDate) ? Colors.red : Colors.grey,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLocationSection(ScheduledDate scheduledDate) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Delivery Location',
          style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        TextFormField(
          onChanged: (value) {
            setState(() {
              _currentlyConfiguringDate = scheduledDate.copyWith(
                location: value,
              );
            });
          },
          initialValue: scheduledDate.location,
          decoration: InputDecoration(
            hintText: 'Enter delivery address...',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
          ),
          maxLines: 2,
        ),
        const SizedBox(height: 10),
        Text(
          'Notes',
          style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        TextFormField(
          onChanged: (value) {
            setState(() {
              _currentlyConfiguringDate = scheduledDate.copyWith(notes: value);
            });
          },
          initialValue: scheduledDate.notes,
          decoration: InputDecoration(
            hintText: 'Add delivery notes for this date (optional)',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
          ),
          maxLines: 2,
        ),
      ],
    );
  }

  // Add this to the _buildCartSection method, after the Edit Items button

  // Then add it to the _buildCartSection method:

  void _showPresetCreatorSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PresetCreatorSheet(
        existingPresets: _userPresets,
        menuItemsFuture: _loadMenuItems(),
        onSavePreset: _saveNewPreset,
      ),
    );
  }

  void _saveNewPreset(
    String name,
    String mealType,
    TimeOfDay time,
    String location,
    menuCart.CartModel cart,
  ) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      if (_userPresets.length >= 4) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'You can only have up to 4 presets. Please delete one first.',
              ),
              backgroundColor: Colors.orange,
            ),
          );
        }
        return;
      }

      // Build an isolated cart copy so this preset never shares state
      final isolatedCart = menuCart.CartModel();
      for (final ci in cart.items) {
        for (int i = 0; i < ci.quantity; i++) {
          isolatedCart.addItem(ci.item);
        }
      }

      final newPreset = OrderPattern(
        id: 'new_${DateTime.now().millisecondsSinceEpoch}',
        name: name,
        description: '',
        time: time,
        location: location,
        mealType: mealType,
        cart: isolatedCart,
        createdAt: DateTime.now(),
        isActive: true,
      );

      await _PatternDataManager.savePattern(user.uid, newPreset);
      await _loadUserPresets();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Preset "$name" saved!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving preset: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _loadUserPresets() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      final presets = await _PatternDataManager.loadUserPatterns(user.uid);

      if (mounted) {
        setState(() {
          _userPresets = presets;
        });
      }
    } catch (e) {
      debugPrint('Error loading presets: $e');
    }
  }

  // ========== MODE GUIDE & PRESET PICKER ==========

  void _showModeGuide() {
    setState(() => _hasSeenGuide = true);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 12,
          bottom: 24 + MediaQuery.of(ctx).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 18),
            const Icon(
              Icons.schedule_rounded,
              size: 44,
              color: Color(0xFFFF7B39),
            ),
            const SizedBox(height: 10),
            Text(
              'Schedule Your Orders',
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              'Plan meals ahead for future dates.\nToday\'s date is not available for scheduling.',
              style: GoogleFonts.poppins(fontSize: 13, color: Colors.grey[500]),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            _buildModeOptionCard(
              icon: Icons.bookmark_rounded,
              title: 'Preset Mode',
              subtitle:
                  'Use a saved order template. Pick a preset with fixed meal, time & items — just set location and tap dates.',
              color: const Color(0xFFFF7B39),
              onTap: () {
                setState(() {
                  _isPresetMode = true;
                  _isManualMode = false;
                });
                Navigator.pop(ctx);
                _promptPresetChoice();
              },
            ),
            const SizedBox(height: 12),
            _buildModeOptionCard(
              icon: Icons.edit_calendar_rounded,
              title: 'Manual Mode',
              subtitle:
                  'Customise each date individually — pick meal type, time, location, and add items your way.',
              color: Colors.blueGrey,
              onTap: () {
                setState(() {
                  _isManualMode = true;
                  _isPresetMode = false;
                  _activePreset = null;
                });
                Navigator.pop(ctx);
              },
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildModeOptionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: color.withOpacity(0.06),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withOpacity(0.3), width: 1.5),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: Colors.grey[600],
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: color),
            ],
          ),
        ),
      ),
    );
  }

  void _promptPresetChoice() {
    final locationCtrl = TextEditingController(text: _presetLocationDraft);
    final notesCtrl = TextEditingController(text: _presetNoteDraft);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final hasPresets = _userPresets.isNotEmpty;
          OrderPattern? picked = _activePreset;
          return DraggableScrollableSheet(
            initialChildSize: hasPresets ? 0.85 : 0.6,
            maxChildSize: 0.95,
            minChildSize: 0.4,
            expand: false,
            builder: (_, scrollCtrl) {
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 8),
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey[300],
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.bookmark_rounded,
                          color: Color(0xFFFF7B39),
                          size: 22,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            hasPresets
                                ? 'Choose a Preset'
                                : 'Create Your First Preset',
                            style: GoogleFonts.poppins(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: SingleChildScrollView(
                      controller: scrollCtrl,
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                      child: hasPresets
                          ? _buildPresetPickerContent(
                              ctx,
                              setModal,
                              locationCtrl,
                              notesCtrl,
                              picked,
                              (p) => setModal(() => picked = p),
                            )
                          : _buildCreateFirstPresetContent(ctx),
                    ),
                  ),
                  if (hasPresets)
                    Container(
                      padding: EdgeInsets.fromLTRB(
                        20,
                        12,
                        20,
                        20 + MediaQuery.of(ctx).viewInsets.bottom,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border(
                          top: BorderSide(color: Colors.grey[200]!),
                        ),
                      ),
                      child: SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: picked != null
                              ? () {
                                  setState(() {
                                    _activePreset = picked;
                                    _isPresetMode = true;
                                    _isManualMode = false;
                                    _presetLocationDraft = locationCtrl.text
                                        .trim();
                                    _presetNoteDraft = notesCtrl.text.trim();
                                  });
                                  Navigator.pop(ctx);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        '"${picked!.name}" activated — tap future dates to schedule',
                                      ),
                                      backgroundColor: const Color(0xFFFF7B39),
                                      duration: const Duration(seconds: 2),
                                    ),
                                  );
                                }
                              : null,
                          icon: const Icon(
                            Icons.check_circle_outline,
                            color: Colors.white,
                          ),
                          label: Text(
                            picked != null
                                ? 'Use "${picked!.name}"'
                                : 'Select a preset above',
                            style: GoogleFonts.poppins(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: picked != null
                                ? const Color(0xFFFF7B39)
                                : Colors.grey[300],
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildPresetPickerContent(
    BuildContext ctx,
    StateSetter setModal,
    TextEditingController locationCtrl,
    TextEditingController notesCtrl,
    OrderPattern? picked,
    void Function(OrderPattern?) onPick,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Your Presets',
          style: GoogleFonts.poppins(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.grey[700],
          ),
        ),
        const SizedBox(height: 10),
        ..._userPresets.map((preset) {
          final isSelected = picked?.id == preset.id;
          return GestureDetector(
            onTap: () => onPick(preset),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isSelected ? const Color(0xFFFFF0E8) : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelected
                      ? const Color(0xFFFF7B39)
                      : Colors.grey[200]!,
                  width: isSelected ? 2 : 1,
                ),
                boxShadow: isSelected
                    ? [
                        BoxShadow(
                          color: const Color(0xFFFF7B39).withOpacity(0.1),
                          blurRadius: 6,
                        ),
                      ]
                    : null,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFFFF7B39)
                          : Colors.grey[100],
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.bookmark_rounded,
                      color: isSelected ? Colors.white : Colors.grey[400],
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          preset.name,
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _presetInfoChip(
                              Icons.access_time,
                              _formatTimeOfDay(preset.time),
                            ),
                            _presetInfoChip(Icons.restaurant, preset.mealType),
                            _presetInfoChip(
                              Icons.lunch_dining,
                              '${preset.cart.totalItems} items',
                            ),
                            _presetInfoChip(
                              Icons.attach_money,
                              'BND ${preset.cart.totalPrice.toStringAsFixed(2)}',
                            ),
                          ],
                        ),
                        if (preset.description.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            preset.description,
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: Colors.grey[500],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (isSelected)
                    const Icon(
                      Icons.check_circle,
                      color: Color(0xFFFF7B39),
                      size: 20,
                    ),
                ],
              ),
            ),
          );
        }),
        TextButton.icon(
          onPressed: () {
            Navigator.pop(ctx);
            _showCreatePresetFromCurrent();
          },
          icon: const Icon(Icons.add, size: 16, color: Color(0xFFFF7B39)),
          label: Text(
            'Create a new preset',
            style: GoogleFonts.poppins(
              fontSize: 13,
              color: const Color(0xFFFF7B39),
            ),
          ),
        ),
        const Divider(height: 24),
        Text(
          'Delivery Details for This Run',
          style: GoogleFonts.poppins(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.grey[700],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'These details apply to all dates you schedule with this preset.',
          style: GoogleFonts.poppins(fontSize: 12, color: Colors.grey[500]),
        ),
        const SizedBox(height: 10),
        TextFormField(
          controller: locationCtrl,
          decoration: InputDecoration(
            labelText: 'Delivery Address',
            hintText: 'Where should your order be delivered?',
            prefixIcon: const Icon(Icons.location_on_outlined),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: notesCtrl,
          maxLines: 2,
          decoration: InputDecoration(
            labelText: 'Notes (Optional)',
            hintText: 'e.g., leave at the door, call on arrival...',
            prefixIcon: const Icon(Icons.notes_outlined),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _presetInfoChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.grey[100],
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: Colors.grey[600]),
          const SizedBox(width: 3),
          Text(
            label,
            style: GoogleFonts.poppins(fontSize: 11, color: Colors.grey[700]),
          ),
        ],
      ),
    );
  }

  Widget _buildCreateFirstPresetContent(BuildContext ctx) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(height: 20),
        Icon(Icons.bookmark_add_outlined, size: 52, color: Colors.grey[400]),
        const SizedBox(height: 12),
        Text(
          'No presets yet',
          style: GoogleFonts.poppins(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: Colors.grey[700],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Create a preset to save your favourite order — including meal type, time, and items. Location is entered each time you use a preset.',
          style: GoogleFonts.poppins(fontSize: 13, color: Colors.grey[500]),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _showCreatePresetFromCurrent();
            },
            icon: const Icon(Icons.add, color: Colors.white),
            label: Text(
              'Create My First Preset',
              style: GoogleFonts.poppins(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF7B39),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: () {
            setState(() {
              _isManualMode = true;
              _isPresetMode = false;
            });
            Navigator.pop(ctx);
          },
          child: Text(
            'Switch to Manual Mode instead',
            style: GoogleFonts.poppins(color: Colors.grey[600], fontSize: 13),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  /// Orange banner shown when a preset is active.
  Widget _buildActivePresetBanner() {
    final preset = _activePreset;
    if (preset == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFF7B39),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.bookmark, color: Colors.white, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Active preset: ${preset.name}',
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                Text(
                  'Tap a date to schedule • ${preset.cart.totalItems} items • BND ${preset.cart.totalPrice.toStringAsFixed(2)} • ${preset.mealType}',
                  style: GoogleFonts.poppins(
                    color: Colors.white.withOpacity(0.9),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: _deactivatePreset,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.25),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Done',
                style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Add this widget to display presets in the main content
  Widget _buildPresetsSection() {
    if (_userPresets.isEmpty) return const SizedBox();

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      child: ExpansionTile(
        title: Row(
          children: [
            Icon(Icons.bookmark, color: const Color(0xFFFF7B39)),
            const SizedBox(width: 8),
            Text(
              'My Presets (${_userPresets.length}/4)',
              style: GoogleFonts.poppins(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: _userPresets.map(_buildPresetCard).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPresetCard(OrderPattern preset) {
    final isActive = _activePreset?.id == preset.id;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: isActive
            ? const BorderSide(color: Color(0xFFFF7B39), width: 2)
            : BorderSide(color: Colors.grey[200]!),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isActive ? Icons.bookmark : Icons.bookmark_border,
                  color: const Color(0xFFFF7B39),
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    preset.name,
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ),
                // Activate / Deactivate toggle pill
                GestureDetector(
                  onTap: () =>
                      isActive ? _deactivatePreset() : _activatePreset(preset),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: isActive
                          ? const Color(0xFFFF7B39)
                          : const Color(0xFFFFF0E8),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      isActive ? 'Active ✓' : 'Activate',
                      style: GoogleFonts.poppins(
                        color: isActive
                            ? Colors.white
                            : const Color(0xFFFF7B39),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: () => _deletePreset(preset),
                  child: Icon(
                    Icons.delete_outline,
                    size: 20,
                    color: Colors.grey[400],
                  ),
                ),
              ],
            ),
            if (preset.description.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                preset.description,
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  color: Colors.grey[600],
                ),
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                _presetChip(Icons.access_time, _formatTimeOfDay(preset.time)),
                _presetChip(Icons.restaurant, preset.mealType),
                _presetChip(
                  Icons.shopping_bag_outlined,
                  '${preset.cart.totalItems} items',
                ),
                _presetChip(
                  Icons.attach_money,
                  'BND ${preset.cart.totalPrice.toStringAsFixed(2)}',
                ),
                if (preset.location.isNotEmpty)
                  _presetChip(Icons.location_on_outlined, preset.location),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _presetChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.grey[100],
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: Colors.grey[600]),
          const SizedBox(width: 4),
          Text(
            label,
            style: GoogleFonts.poppins(fontSize: 11, color: Colors.grey[700]),
          ),
        ],
      ),
    );
  }

  void _deletePreset(OrderPattern preset) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete Preset?'),
        content: Text('Are you sure you want to delete "${preset.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (shouldDelete == true) {
      try {
        final user = FirebaseAuth.instance.currentUser;
        if (user == null) return;

        await _PatternDataManager.deletePattern(user.uid, preset.id);
        await _loadUserPresets();

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Preset "${preset.name}" deleted'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error deleting preset: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  // In the _buildConfigActions method, change the button text:
  Widget _buildConfigActions(
    ScheduledDate scheduledDate,
    menuCart.CartModel cart,
  ) {
    final canSave =
        scheduledDate.location.trim().isNotEmpty &&
        cart.items.isNotEmpty &&
        scheduledDate.mealType.isNotEmpty &&
        !_hasTimeConflict(scheduledDate);

    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: _onCloseButtonPressed,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Cancel',
              style: TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ElevatedButton(
            onPressed: canSave
                ? () => _saveScheduledDate(scheduledDate, cart)
                : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: canSave ? const Color(0xFFFF7B39) : Colors.grey,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(
              canSave ? 'Save Schedule' : 'Incomplete',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ========== UTILITY METHODS ==========
  void _saveScheduledDate(
    ScheduledDate scheduledDate,
    menuCart.CartModel cart,
  ) {
    final updatedDate = scheduledDate.copyWith(cart: cart);
    _addOrUpdateScheduledDate(updatedDate);
  }

  void _addOrUpdateScheduledDate(ScheduledDate scheduledDate) {
    setState(() {
      final existingIndex = _scheduledDates.indexWhere(
        (sd) =>
            sd.date.year == scheduledDate.date.year &&
            sd.date.month == scheduledDate.date.month &&
            sd.date.day == scheduledDate.date.day &&
            sd.time.hour == scheduledDate.time.hour &&
            sd.time.minute == scheduledDate.time.minute,
      );

      if (existingIndex != -1) {
        _scheduledDates[existingIndex] = scheduledDate;
        if (scheduledDate.orderId != null) {
          _updateScheduledOrderInDatabase(scheduledDate);
        }
      } else {
        _scheduledDates.add(scheduledDate);
        _createTemporaryScheduledOrder(scheduledDate);
      }

      _scheduledDates.sortByDateTime();
      _currentlyConfiguringDate = null;
      _selectedDateForHighlight = null;
    });
  }

  Widget _buildCartItemRow(
    menuCart.CartModel cart,
    menuCart.CartItem cartItem,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.circle, size: 6, color: Colors.grey),
                    Text(
                      ' ${cartItem.item.title}',
                      style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                Text(
                  'BND ${cartItem.totalPrice.toStringAsFixed(2)}',
                  style: TextStyle(color: Colors.grey[600]),
                ),
              ],
            ),
          ),
          _buildQuantityControls(cart, cartItem),
        ],
      ),
    );
  }

  Widget _buildQuantityControls(
    menuCart.CartModel cart,
    menuCart.CartItem cartItem,
  ) {
    return Row(
      children: [
        IconButton(
          icon: Icon(
            Icons.remove,
            size: 15,
            color: cartItem.quantity > 1 ? Colors.red : Colors.grey[400],
          ),
          onPressed: cartItem.quantity > 1
              ? () => _updateQuantity(cart, cartItem, cartItem.quantity - 1)
              : null,
        ),
        Text(
          cartItem.quantity.toString(),
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
        IconButton(
          icon: Icon(Icons.add, size: 15, color: Colors.green),
          onPressed: () =>
              _updateQuantity(cart, cartItem, cartItem.quantity + 1),
        ),
        const SizedBox(width: 8),
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: Colors.red,
            borderRadius: BorderRadius.circular(4),
          ),
          child: IconButton(
            icon: const Icon(
              Icons.delete_outline,
              size: 18,
              color: Colors.white,
            ),
            onPressed: () => _removeItem(cart, cartItem.item.title),
          ),
        ),
      ],
    );
  }

  void _updateQuantity(
    menuCart.CartModel cart,
    menuCart.CartItem cartItem,
    int newQuantity,
  ) {
    setState(() {
      cart.updateQuantity(cartItem.item.title, newQuantity);
    });
  }

  void _removeItem(menuCart.CartModel cart, String itemTitle) {
    setState(() {
      cart.removeItem(itemTitle);
    });
  }

  List<DateTime> _getWeekDates(DateTime start) {
    final monday = start.subtract(Duration(days: start.weekday - 1));
    return List.generate(7, (index) => monday.add(Duration(days: index)));
  }

  List<ScheduledDate> _getAllActiveOrders() {
    final all = [..._existingOrders.values, ..._scheduledDates];
    return all.getActiveOrders();
  }

  bool _hasScheduledDatesOnDate(DateTime date) {
    return _scheduledDates.any(
          (sd) =>
              sd.date.year == date.year &&
              sd.date.month == date.month &&
              sd.date.day == date.day,
        ) ||
        _existingOrders.values.any(
          (sd) =>
              sd.date.year == date.year &&
              sd.date.month == date.month &&
              sd.date.day == date.day,
        );
  }

  List<ScheduledDate> _getScheduledDatesOnDate(DateTime date) {
    return [
      ..._scheduledDates.where(
        (sd) =>
            sd.date.year == date.year &&
            sd.date.month == date.month &&
            sd.date.day == date.day,
      ),
      ..._existingOrders.values.where(
        (sd) =>
            sd.date.year == date.year &&
            sd.date.month == date.month &&
            sd.date.day == date.day,
      ),
    ];
  }

  bool _isDateHighlighted(DateTime date) {
    return _selectedDateForHighlight != null &&
        _selectedDateForHighlight!.year == date.year &&
        _selectedDateForHighlight!.month == date.month &&
        _selectedDateForHighlight!.day == date.day;
  }

  bool _isDatePast(DateTime date, DateTime now) {
    final dateOnly = DateTime(date.year, date.month, date.day);
    final todayOnly = DateTime(now.year, now.month, now.day);
    return !dateOnly.isAfter(todayOnly); // disallow today and past
  }

  List<String> _getAvailableMealTypes(DateTime selectedDate) {
    return _mealTimes.keys
        .where((mealType) => _isMealTypeAvailable(mealType, selectedDate))
        .toList();
  }

  bool _isMealTypeAvailable(String mealType, DateTime selectedDate) {
    final now = Provider.of<DateTimeProvider>(context, listen: false).localNow;
    final sixHoursFromNow = now.add(const Duration(hours: 6));

    final selectedDateOnly = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
    );
    final todayOnly = DateTime(now.year, now.month, now.day);

    if (selectedDateOnly.isAfter(todayOnly)) return true;

    final mealTimeRange = _mealTimes[mealType];
    if (mealTimeRange == null) return false;

    final mealStartTime = mealTimeRange['start']!;
    final mealStartDateTime = DateTime(
      now.year,
      now.month,
      now.day,
      mealStartTime.hour,
      mealStartTime.minute,
    );

    return mealStartDateTime.isAfter(sixHoursFromNow);
  }

  List<TimeOfDay> _getAvailableTimeSlots(DateTime date, String mealType) {
    final mealTimeRange = _mealTimes[mealType];
    if (mealTimeRange == null) return [];

    final startTime = mealTimeRange['start']!;
    final endTime = mealTimeRange['end']!;
    final availableSlots = <TimeOfDay>[];

    TimeOfDay currentTime = startTime;

    while (_isTimeOfDayBeforeOrEqual(currentTime, endTime)) {
      availableSlots.add(currentTime);
      int newMinutes = currentTime.minute + 30;
      int newHour = currentTime.hour;
      if (newMinutes >= 60) {
        newMinutes -= 60;
        newHour++;
      }
      currentTime = TimeOfDay(hour: newHour, minute: newMinutes);
    }

    return availableSlots;
  }

  bool _isTimeOfDayBeforeOrEqual(TimeOfDay time1, TimeOfDay time2) {
    if (time1.hour < time2.hour) return true;
    if (time1.hour == time2.hour && time1.minute <= time2.minute) return true;
    return false;
  }

  bool _hasTimeConflict(ScheduledDate newScheduledDate) {
    bool sameDay(DateTime a, DateTime b) {
      return a.year == b.year && a.month == b.month && a.day == b.day;
    }

    final existing = [..._existingOrders.values, ..._scheduledDates];

    return existing.any((sd) {
      if (sameDay(sd.date, newScheduledDate.date) == false) return false;

      final sdStatus = sd.deliveryStatus.toLowerCase();
      if (sdStatus == 'delivered' ||
          sdStatus == 'completed' ||
          sdStatus == 'cancelled') {
        return false;
      }
      if (sdStatus == _kTempStatus) return false;

      final sameOrder =
          sd.orderId != null && sd.orderId == newScheduledDate.orderId;
      if (sameOrder) return false;

      final sameTime =
          sd.time.hour == newScheduledDate.time.hour &&
          sd.time.minute == newScheduledDate.time.minute;
      return sameTime;
    });
  }

  Future<void> _selectExactTime() async {
    if (_currentlyConfiguringDate == null) return;

    final selectedTimeRange = _mealTimes[_currentlyConfiguringDate!.mealType];
    if (selectedTimeRange == null) return;

    final time = await showTimePicker(
      context: context,
      initialTime: _currentlyConfiguringDate!.time,
    );

    if (time != null) {
      final start = selectedTimeRange['start']!;
      final end = selectedTimeRange['end']!;

      if (_isTimeInRange(time, start, end)) {
        setState(() {
          _currentlyConfiguringDate = _currentlyConfiguringDate!.copyWith(
            time: time,
          );
        });
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Please select a time between ${_formatTimeOfDay(start)} and ${_formatTimeOfDay(end)}',
            ),
          ),
        );
      }
    }
  }

  bool _isTimeInRange(TimeOfDay time, TimeOfDay start, TimeOfDay end) {
    final timeInMinutes = time.hour * 60 + time.minute;
    final startInMinutes = start.hour * 60 + start.minute;
    final endInMinutes = end.hour * 60 + end.minute;
    return timeInMinutes >= startInMinutes && timeInMinutes <= endInMinutes;
  }

  void _handleDateSelection(
    DateTime date,
    List<ScheduledDate> existingSchedules,
  ) {
    if (!_isPresetMode && !_isManualMode) {
      _showModeGuide();
      return;
    }

    if (_isPresetMode && _activePreset == null) {
      _promptPresetChoice();
      return;
    }

    // Preset mode: instantly apply or toggle the preset on this date
    if (_activePreset != null) {
      _applyPresetToDate(date, existingSchedules);
      return;
    }

    if (existingSchedules.isNotEmpty) {
      _showScheduleActionDialog(date, existingSchedules);
    } else {
      _createNewScheduleForDate(date);
    }
  }

  /// Instantly applies the active preset to [date], or removes it if already applied.
  void _applyPresetToDate(
    DateTime date,
    List<ScheduledDate> existingSchedules,
  ) {
    final preset = _activePreset!;

    // Check if this date already has this preset applied (time + mealType match)
    final alreadyApplied = existingSchedules.any(
      (s) =>
          s.time.hour == preset.time.hour &&
          s.time.minute == preset.time.minute &&
          s.mealType == preset.mealType,
    );

    if (alreadyApplied) {
      // Toggle off: remove that scheduled date
      setState(() {
        _scheduledDates.removeWhere(
          (sd) =>
              sd.date.year == date.year &&
              sd.date.month == date.month &&
              sd.date.day == date.day &&
              sd.time.hour == preset.time.hour &&
              sd.time.minute == preset.time.minute,
        );
      });
      return;
    }

    // Build a fresh cart copy from preset
    final presetCart = menuCart.CartModel();
    for (final item in preset.cart.items) {
      for (int i = 0; i < item.quantity; i++) {
        presetCart.addItem(item.item);
      }
    }

    final newScheduledDate = ScheduledDate(
      date: date,
      time: preset.time,
      location: _presetLocationDraft.isNotEmpty
          ? _presetLocationDraft
          : preset.location,
      mealType: preset.mealType,
      cart: presetCart,
      notes: _presetNoteDraft,
    );

    _addOrUpdateScheduledDate(newScheduledDate);
  }

  void _activatePreset(OrderPattern preset) {
    setState(() => _activePreset = preset);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '"${preset.name}" activated — tap dates to schedule instantly',
        ),
        backgroundColor: const Color(0xFFFF7B39),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _deactivatePreset() {
    setState(() => _activePreset = null);
  }

  void _showScheduleActionDialog(
    DateTime date,
    List<ScheduledDate> existingSchedules,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Schedule for ${DateFormat('EEE, MMM d').format(date)}',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
        content: _buildScheduleActionDialogContent(existingSchedules),
        actions: _buildScheduleActionDialogActions(date, existingSchedules),
      ),
    );
  }

  Widget _buildScheduleActionDialogContent(
    List<ScheduledDate> existingSchedules,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'This date already has ${existingSchedules.length} scheduled order${existingSchedules.length > 1 ? 's' : ''}:',
        ),
        const SizedBox(height: 12),
        ...existingSchedules.take(3).map(_buildExistingScheduleItem),
        if (existingSchedules.length > 3)
          Text(
            '+ ${existingSchedules.length - 3} more',
            style: TextStyle(fontSize: 11, color: Colors.grey[600]),
          ),
        const SizedBox(height: 16),
        const Text(
          'What would you like to do?',
          style: TextStyle(fontWeight: FontWeight.w500),
        ),
      ],
    );
  }

  Widget _buildExistingScheduleItem(ScheduledDate schedule) {
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(Icons.access_time, size: 16, color: Colors.grey[600]),
      title: Text(
        '${_formatTimeOfDay(schedule.time)} • ${schedule.mealType}',
        style: TextStyle(fontSize: 12),
      ),
      subtitle: schedule.cart?.items.isNotEmpty == true
          ? Text(
              '${schedule.cart!.totalItems} items • BND ${schedule.cart!.totalPrice.toStringAsFixed(2)}',
              style: TextStyle(fontSize: 11, color: Colors.grey[600]),
            )
          : null,
    );
  }

  List<Widget> _buildScheduleActionDialogActions(
    DateTime date,
    List<ScheduledDate> existingSchedules,
  ) {
    return [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      OutlinedButton(
        onPressed: () {
          Navigator.pop(context);
          _createNewScheduleForDate(date);
        },
        child: const Text('Add New Schedule'),
      ),
      ElevatedButton(
        onPressed: () {
          Navigator.pop(context);
          _showExistingSchedulesSelection(date, existingSchedules);
        },
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFFFF7B39),
        ),
        child: const Text(
          'Update Existing',
          style: TextStyle(color: Colors.white),
        ),
      ),
    ];
  }

  void _showExistingSchedulesSelection(
    DateTime date,
    List<ScheduledDate> existingSchedules,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          'Select Schedule to Update',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: existingSchedules.length,
            itemBuilder: (context, index) {
              final schedule = existingSchedules[index];
              return _buildScheduleSelectionCard(schedule);
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _createNewScheduleForDate(date);
            },
            child: const Text('Add New Instead'),
          ),
        ],
      ),
    );
  }

  Widget _buildScheduleSelectionCard(ScheduledDate schedule) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        leading: Icon(
          Icons.access_time,
          color: const Color(0xFFFF7B39),
          size: 20,
        ),
        title: Text(
          '${_formatTimeOfDay(schedule.time)} • ${schedule.mealType}',
          style: const TextStyle(fontWeight: FontWeight.w500),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (schedule.location.isNotEmpty)
              Text(
                schedule.location,
                style: const TextStyle(fontSize: 12),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            if (schedule.cart?.items.isNotEmpty == true)
              Text(
                '${schedule.cart!.totalItems} items • BND ${schedule.cart!.totalPrice.toStringAsFixed(2)}',
                style: TextStyle(fontSize: 11, color: Colors.grey[600]),
              ),
          ],
        ),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
        onTap: () {
          Navigator.pop(context);
          _editScheduledDate(schedule);
        },
      ),
    );
  }

  void _createNewScheduleForDate(DateTime date) {
    final newCart = menuCart.CartModel();
    final currentCart = Provider.of<menuCart.CartModel>(context, listen: false);

    for (var item in currentCart.items) {
      newCart.addItem(item.item);
    }

    final newScheduledDate = ScheduledDate(
      date: date,
      time: const TimeOfDay(hour: 12, minute: 0),
      location: '',
      notes: '',
      mealType: '',
      cart: newCart,
    );

    setState(() {
      _selectedDateForHighlight = date;
      _currentlyConfiguringDate = newScheduledDate;
    });
  }

  void _clearAllSelections() {
    setState(() {
      _scheduledDates.clear();
      _currentlyConfiguringDate = null;
      _selectedDateForHighlight = null;
    });
  }

  void _proceedToCheckout() async {
    final userId = widget.userId;
    if (userId == null) return;

    final tempOrderIds = _scheduledDates
        .map((e) => e.orderId)
        .whereType<String>()
        .toList();

    final bool? paymentOk = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => Checkout(
          scheduledDates: _scheduledDates,
          totalPrice: _scheduledDates.calculateTotalPrice(),
          userId: userId,
          username: 'User',
          backgroundColor: Colors.white,
        ),
      ),
    );

    if (paymentOk != true && tempOrderIds.isNotEmpty) {
      await _deleteTempOrders(tempOrderIds);
      setState(() {
        _scheduledDates.clear();
      });
    }
  }

  Future<void> _deleteTempOrders(List<String> ids) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || ids.isEmpty) return;

    final batch = FirebaseFirestore.instance.batch();
    for (final id in ids) {
      batch.delete(
        FirebaseFirestore.instance.collection('scheduledOrders').doc(id),
      );
      batch.delete(
        FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('scheduledOrders')
            .doc(id),
      );
    }
    await batch.commit();
  }

  void _manualReload() {
    _loadExistingOrders();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Refreshing orders...'),
        duration: Duration(seconds: 1),
      ),
    );
  }

  void _showSimplifiedMenuForEditing(ScheduledDate scheduledDate) {
    final originalCart = scheduledDate.cart ?? menuCart.CartModel();
    final temporaryCart = _TemporaryCartModel(originalCart);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => FutureBuilder<List<MenuItem>>(
        future: _loadMenuItems(),
        builder: (context, snapshot) {
          final menuItems = snapshot.data ?? createDefaultMenuItems();
          return StatefulBuilder(
            builder: (context, setModalState) {
              return _buildMenuBottomSheet(
                menuItems,
                temporaryCart,
                setModalState,
                scheduledDate,
              );
            },
          );
        },
      ),
    );
  }

  Future<List<MenuItem>> _loadMenuItems() async {
    try {
      return await fetchMenuItems();
    } catch (e) {
      return createDefaultMenuItems();
    }
  }

  Widget _buildMenuBottomSheet(
    List<MenuItem> menuItems,
    _TemporaryCartModel temporaryCart,
    Function setModalState,
    ScheduledDate scheduledDate,
  ) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.8,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(20),
          topRight: Radius.circular(20),
        ),
      ),
      child: Column(
        children: [
          _buildMenuBottomSheetHeader(),
          Expanded(
            child: DefaultTabController(
              length: 2,
              child: Column(
                children: [
                  _buildMenuBottomSheetTabs(),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _buildCurrentItemsTab(temporaryCart, setModalState),
                        _buildAddItemsTab(
                          menuItems,
                          temporaryCart,
                          setModalState,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          _buildMenuBottomSheetFooter(
            temporaryCart,
            scheduledDate,
            setModalState,
          ),
        ],
      ),
    );
  }

  Widget _buildMenuBottomSheetHeader() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.grey[300]!)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Edit Order Items',
            style: GoogleFonts.poppins(
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 24),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }

  Widget _buildMenuBottomSheetTabs() {
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.grey[300]!)),
      ),
      child: TabBar(
        labelColor: const Color(0xFFFF7B39),
        unselectedLabelColor: Colors.grey[600],
        indicatorColor: const Color(0xFFFF7B39),
        tabs: const [
          Tab(
            child: Text(
              'Current Items',
              style: TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
          Tab(
            child: Text(
              'Add Items',
              style: TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCurrentItemsTab(
    _TemporaryCartModel temporaryCart,
    Function setModalState,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: temporaryCart.temporaryCart.items.isEmpty
          ? _buildEmptyCartMessageForModal()
          : Column(
              children: temporaryCart.temporaryCart.items
                  .map(
                    (item) => _buildEditableCartItem(
                      temporaryCart,
                      item,
                      setModalState,
                    ),
                  )
                  .toList(),
            ),
    );
  }

  Widget _buildEmptyCartMessageForModal() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(
        child: Column(
          children: [
            Icon(
              Icons.shopping_cart_outlined,
              size: 40,
              color: Colors.grey[400],
            ),
            const SizedBox(height: 8),
            const Text(
              'No items in cart',
              style: TextStyle(color: Colors.grey),
            ),
            const Text(
              'Switch to "Add Items" tab to add items',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAddItemsTab(
    List<MenuItem> menuItems,
    _TemporaryCartModel temporaryCart,
    Function setModalState,
  ) {
    final groupedItems = _groupMenuItemsByCategory(menuItems);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          ...groupedItems.entries.map((entry) {
            final category = entry.key;
            final items = entry.value;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    category,
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                ...items.map(
                  (menuItem) => _buildAddableMenuItem(
                    menuItem,
                    temporaryCart,
                    setModalState,
                  ),
                ),
                const SizedBox(height: 16),
              ],
            );
          }),
        ],
      ),
    );
  }

  Map<String, List<MenuItem>> _groupMenuItemsByCategory(
    List<MenuItem> menuItems,
  ) {
    final Map<String, List<MenuItem>> grouped = {};
    for (var item in menuItems) {
      grouped.putIfAbsent(item.category, () => []).add(item);
    }
    final categoryOrder = ['Meals', 'Sides', 'Beverages', 'Desserts', 'Other'];
    final sortedGroups = <String, List<MenuItem>>{};
    for (var category in categoryOrder) {
      if (grouped.containsKey(category)) {
        sortedGroups[category] = grouped[category]!;
      }
    }
    for (var category in grouped.keys) {
      if (!sortedGroups.containsKey(category)) {
        sortedGroups[category] = grouped[category]!;
      }
    }
    return sortedGroups;
  }

  Widget _buildEditableCartItem(
    _TemporaryCartModel temporaryCart,
    menuCart.CartItem cartItem,
    Function setModalState,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Row(
        children: [
          _buildItemImage(cartItem.item),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  cartItem.item.title,
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'BND ${cartItem.item.price.toStringAsFixed(2)} each',
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
                Text(
                  '${cartItem.item.calories} kcal • ${cartItem.item.category}',
                  style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                ),
              ],
            ),
          ),
          _buildQuantityControlsForModal(
            temporaryCart,
            cartItem,
            setModalState,
          ),
          _buildDeleteButton(temporaryCart, cartItem.item.title, setModalState),
        ],
      ),
    );
  }

  Widget _buildItemImage(MenuItem item) {
    return Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(
        color: Colors.grey[100],
        borderRadius: BorderRadius.circular(8),
      ),
      child: item.imageUrl != null && item.imageUrl!.isNotEmpty
          ? ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(
                item.imageUrl!,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return Icon(item.icon, color: Colors.grey[600], size: 20);
                },
              ),
            )
          : Icon(item.icon, color: Colors.grey[600], size: 20),
    );
  }

  Widget _buildQuantityControlsForModal(
    _TemporaryCartModel temporaryCart,
    menuCart.CartItem cartItem,
    Function setModalState,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: Icon(
              Icons.remove,
              size: 18,
              color: cartItem.quantity > 1 ? Colors.red : Colors.grey[400],
            ),
            onPressed: cartItem.quantity > 1
                ? () {
                    temporaryCart.temporaryCart.updateQuantity(
                      cartItem.item.title,
                      cartItem.quantity - 1,
                    );
                    setModalState(() {});
                  }
                : null,
          ),
          Text(
            cartItem.quantity.toString(),
            style: GoogleFonts.poppins(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add, size: 18, color: Colors.green),
            onPressed: () {
              temporaryCart.temporaryCart.updateQuantity(
                cartItem.item.title,
                cartItem.quantity + 1,
              );
              setModalState(() {});
            },
          ),
        ],
      ),
    );
  }

  Widget _buildDeleteButton(
    _TemporaryCartModel temporaryCart,
    String itemTitle,
    Function setModalState,
  ) {
    return IconButton(
      icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
      onPressed: () {
        temporaryCart.temporaryCart.removeItem(itemTitle);
        setModalState(() {});
      },
    );
  }

  Widget _buildAddableMenuItem(
    MenuItem menuItem,
    _TemporaryCartModel temporaryCart,
    Function setModalState,
  ) {
    final existingCartItem = temporaryCart.temporaryCart.items.firstWhere(
      (item) => item.item.title == menuItem.title,
      orElse: () => menuCart.CartItem(item: menuItem, quantity: 0),
    );
    final isInCart = existingCartItem.quantity > 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isInCart
              ? const Color(0xFFFF7B39).withOpacity(0.3)
              : Colors.grey[200]!,
        ),
      ),
      child: Row(
        children: [
          _buildItemImage(menuItem),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  menuItem.title,
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'BND ${menuItem.price.toStringAsFixed(2)}',
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
                Text(
                  '${menuItem.calories} kcal • ${menuItem.protein}g protein',
                  style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                ),
              ],
            ),
          ),
          isInCart
              ? _buildInCartControls(
                  temporaryCart,
                  existingCartItem,
                  setModalState,
                )
              : _buildAddButton(temporaryCart, menuItem, setModalState),
        ],
      ),
    );
  }

  Widget _buildInCartControls(
    _TemporaryCartModel temporaryCart,
    menuCart.CartItem existingCartItem,
    Function setModalState,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFF7B39),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.remove, size: 18, color: Colors.white),
            onPressed: () {
              if (existingCartItem.quantity > 1) {
                temporaryCart.temporaryCart.updateQuantity(
                  existingCartItem.item.title,
                  existingCartItem.quantity - 1,
                );
              } else {
                temporaryCart.temporaryCart.removeItem(
                  existingCartItem.item.title,
                );
              }
              setModalState(() {});
            },
          ),
          Text(
            existingCartItem.quantity.toString(),
            style: GoogleFonts.poppins(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add, size: 18, color: Colors.white),
            onPressed: () {
              temporaryCart.temporaryCart.updateQuantity(
                existingCartItem.item.title,
                existingCartItem.quantity + 1,
              );
              setModalState(() {});
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAddButton(
    _TemporaryCartModel temporaryCart,
    MenuItem menuItem,
    Function setModalState,
  ) {
    return ElevatedButton(
      onPressed: () {
        temporaryCart.temporaryCart.addItem(menuItem);
        setModalState(() {});
      },
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.grey[100],
        foregroundColor: Colors.black,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        elevation: 0,
      ),
      child: const Text('Add', style: TextStyle(fontWeight: FontWeight.w500)),
    );
  }

  Widget _buildMenuBottomSheetFooter(
    _TemporaryCartModel temporaryCart,
    ScheduledDate scheduledDate,
    Function setModalState,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: Colors.grey[300]!)),
        color: Colors.white,
      ),
      child: Column(
        children: [
          _buildFooterTotals(temporaryCart),
          const SizedBox(height: 16),
          _buildFooterActions(temporaryCart, scheduledDate, setModalState),
        ],
      ),
    );
  }

  Widget _buildFooterTotals(_TemporaryCartModel temporaryCart) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Total Items:',
              style: TextStyle(fontWeight: FontWeight.w500),
            ),
            Text(
              '${temporaryCart.temporaryCart.totalItems} items',
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const Text(
              'Total Price:',
              style: TextStyle(fontWeight: FontWeight.w500),
            ),
            Text(
              'BND ${temporaryCart.temporaryCart.totalPrice.toStringAsFixed(2)}',
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: const Color(0xFFFF7B39),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFooterActions(
    _TemporaryCartModel temporaryCart,
    ScheduledDate scheduledDate,
    Function setModalState,
  ) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () => Navigator.pop(context),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Cancel',
              style: TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ElevatedButton(
            onPressed: () {
              temporaryCart.applyChanges();
              setState(() {
                _currentlyConfiguringDate = scheduledDate.copyWith(
                  cart: temporaryCart.originalCart,
                );
              });
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF7B39),
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Save Changes',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _onCloseButtonPressed() {
    setState(() {
      _currentlyConfiguringDate = null;
      _selectedDateForHighlight = null;
    });
  }

  Future<void> _updateScheduledOrderInDatabase(
    ScheduledDate scheduledDate,
  ) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || scheduledDate.orderId == null) return;

      await _FirebaseOptimizer.batchUpdateOrders(user.uid, [scheduledDate]);
    } catch (e) {
      debugPrint('❌ Error updating scheduled order in database: $e');
    }
  }

  Future<void> _createTemporaryScheduledOrder(ScheduledDate sd) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final cart = sd.cart;
    if (cart == null) return;

    final id = 'temp_${user.uid}_${DateTime.now().millisecondsSinceEpoch}';

    final data = {
      'userId': user.uid,
      'date': sd.date.toIso8601String(),
      'time': _formatTimeOfDay(sd.time),
      'location': sd.location,
      'mealType': sd.mealType,
      'notes': sd.notes,
      'items': _serializeCartItems(cart),
      'totalItems': cart.totalItems,
      'totalPrice': cart.totalPrice,
      'totalCalories': cart.totalCalories,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      'status': _kTempStatus,
      'isProcessed': false,
      'ttl': DateTime.now()
          .add(const Duration(hours: 1))
          .millisecondsSinceEpoch,
    };

    final batch = FirebaseFirestore.instance.batch()
      ..set(
        FirebaseFirestore.instance.collection('scheduledOrders').doc(id),
        data,
      )
      ..set(
        FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('scheduledOrders')
            .doc(id),
        data,
      );

    await batch.commit();

    final index = _scheduledDates.indexWhere(
      (e) => e.date == sd.date && e.time == sd.time,
    );
    if (index != -1) {
      setState(() {
        _scheduledDates[index] = _scheduledDates[index].copyWith(orderId: id);
      });
    }
  }

  List<Map<String, dynamic>> _serializeCartItems(menuCart.CartModel cart) {
    return cart.items.map((cartItem) {
      return {
        'title': cartItem.item.title,
        'quantity': cartItem.quantity,
        'price': cartItem.item.price,
        'totalPrice': cartItem.totalPrice,
        'category': cartItem.item.category,
        'calories': cartItem.item.calories,
        'protein': cartItem.item.protein,
        'carbs': cartItem.item.carbs,
        'fats': cartItem.item.fats,
      };
    }).toList();
  }

  void _editScheduledDate(ScheduledDate scheduledDate) {
    setState(() {
      _currentlyConfiguringDate = scheduledDate.copyWith();
      _selectedDateForHighlight = scheduledDate.date;
    });
  }

  String _formatTimeOfDay(TimeOfDay tod) {
    final now = DateTime.now();
    final dt = DateTime(now.year, now.month, now.day, tod.hour, tod.minute);
    return DateFormat.jm().format(dt);
  }

  @override
  void dispose() {
    _expandController.dispose();
    super.dispose();
  }
}

// ========== PATTERN ORDERING MODELS ==========
class OrderPattern {
  final String id;
  final String name;
  final String description;
  final TimeOfDay time;
  final String location;
  final String mealType;
  final menuCart.CartModel cart;
  final DateTime createdAt;
  final bool isActive;

  const OrderPattern({
    required this.id,
    required this.name,
    required this.description,
    required this.time,
    required this.location,
    required this.mealType,
    required this.cart,
    required this.createdAt,
    this.isActive = true,
  });

  OrderPattern copyWith({
    String? id,
    String? name,
    String? description,
    TimeOfDay? time,
    String? location,
    String? mealType,
    menuCart.CartModel? cart,
    DateTime? createdAt,
    bool? isActive,
  }) {
    return OrderPattern(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      time: time ?? this.time,
      location: location ?? this.location,
      mealType: mealType ?? this.mealType,
      cart: cart ?? this.cart,
      createdAt: createdAt ?? this.createdAt,
      isActive: isActive ?? this.isActive,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'name': name,
      'description': description,
      'time': _formatTimeOfDay(time),
      'location': location,
      'mealType': mealType,
      'items': _serializeCartItems(cart),
      'totalItems': cart.totalItems,
      'totalPrice': cart.totalPrice,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'isActive': isActive,
    };
  }

  static OrderPattern fromFirestore(String id, Map<String, dynamic> data) {
    final cart = menuCart.CartModel();
    final itemsData = data['items'] as List<dynamic>? ?? [];

    for (final itemData in itemsData) {
      try {
        final menuItem = MenuItem(
          title: itemData['title']?.toString() ?? 'Unknown Item',
          price: (itemData['price'] ?? 0).toDouble(),
          calories: (itemData['calories'] ?? 0).toDouble(),
          protein: (itemData['protein'] ?? 0).toDouble(),
          carbs: (itemData['carbs'] ?? 0).toDouble(),
          fats: (itemData['fats'] ?? 0).toDouble(),
          category: itemData['category']?.toString() ?? 'Meals',
          icon: Icons.restaurant,
        );

        final quantity = ((itemData['quantity'] ?? 1) as num).toInt();
        for (int i = 0; i < quantity; i++) {
          cart.addItem(menuItem);
        }
      } catch (e) {
        debugPrint('Error adding item to pattern cart: $e');
      }
    }

    return OrderPattern(
      id: id,
      name: data['name']?.toString() ?? 'Unnamed Pattern',
      description: data['description']?.toString() ?? '',
      time: _parseTime(data['time']?.toString() ?? '12:00 PM'),
      location: data['location']?.toString() ?? '',
      mealType: data['mealType']?.toString() ?? 'Lunch',
      cart: cart,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        data['createdAt'] ?? DateTime.now().millisecondsSinceEpoch,
      ),
      isActive: data['isActive'] ?? true,
    );
  }

  static List<Map<String, dynamic>> _serializeCartItems(
    menuCart.CartModel cart,
  ) {
    return cart.items.map((cartItem) {
      return {
        'title': cartItem.item.title,
        'quantity': cartItem.quantity,
        'price': cartItem.item.price,
        'totalPrice': cartItem.totalPrice,
        'category': cartItem.item.category,
        'calories': cartItem.item.calories,
        'protein': cartItem.item.protein,
        'carbs': cartItem.item.carbs,
        'fats': cartItem.item.fats,
      };
    }).toList();
  }

  static TimeOfDay _parseTime(String timeString) {
    final timeFormat = DateFormat.jm();
    final dateTime = timeFormat.parse(timeString);
    return TimeOfDay.fromDateTime(dateTime);
  }

  static String _formatTimeOfDay(TimeOfDay tod) {
    final now = DateTime.now();
    final dt = DateTime(now.year, now.month, now.day, tod.hour, tod.minute);
    return DateFormat.jm().format(dt);
  }
}

// ========== PATTERN DATA MANAGER ==========
class _PatternDataManager {
  static Future<List<OrderPattern>> loadUserPatterns(String userId) async {
    try {
      final querySnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('orderPatterns')
          .where('isActive', isEqualTo: true)
          .orderBy('createdAt', descending: true)
          .get();

      return querySnapshot.docs
          .map((doc) => OrderPattern.fromFirestore(doc.id, doc.data()))
          .toList();
    } catch (e) {
      debugPrint('Error loading patterns: $e');
      return [];
    }
  }

  static Future<void> savePattern(String userId, OrderPattern pattern) async {
    try {
      final patternData = pattern.toFirestore();

      if (pattern.id.startsWith('new_')) {
        // Create new pattern
        await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('orderPatterns')
            .add(patternData);
      } else {
        // Update existing pattern
        await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('orderPatterns')
            .doc(pattern.id)
            .update(patternData);
      }
    } catch (e) {
      debugPrint('Error saving pattern: $e');
      rethrow;
    }
  }

  static Future<void> deletePattern(String userId, String patternId) async {
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('orderPatterns')
          .doc(patternId)
          .update({'isActive': false});
    } catch (e) {
      debugPrint('Error deleting pattern: $e');
      rethrow;
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  PRESET CREATOR  –  4-step bottom sheet
//  Step 0: Name  |  Step 1: Items  |  Step 2: Time  |  Step 3: Location
// ─────────────────────────────────────────────────────────────────────────────
class _PresetCreatorSheet extends StatefulWidget {
  final List<OrderPattern> existingPresets;
  final Future<List<MenuItem>> menuItemsFuture;
  final void Function(
    String name,
    String mealType,
    TimeOfDay time,
    String location,
    menuCart.CartModel cart,
  )
  onSavePreset;

  const _PresetCreatorSheet({
    required this.existingPresets,
    required this.menuItemsFuture,
    required this.onSavePreset,
  });

  @override
  State<_PresetCreatorSheet> createState() => _PresetCreatorSheetState();
}

class _PresetCreatorSheetState extends State<_PresetCreatorSheet> {
  int _step = 0;

  // Step 0 – name
  final _nameCtrl = TextEditingController();

  // Step 1 – items  (own isolated cart, no link to main app cart)
  final menuCart.CartModel _presetCart = menuCart.CartModel();

  // Step 2 – meal type + time
  String _mealType = 'Lunch';
  TimeOfDay _time = const TimeOfDay(hour: 12, minute: 0);

  // Step 3 – location
  final _locationCtrl = TextEditingController();

  static const Map<String, Map<String, TimeOfDay>> _mealSlots = {
    'Breakfast': {
      'start': TimeOfDay(hour: 6, minute: 0),
      'end': TimeOfDay(hour: 10, minute: 59),
    },
    'Lunch': {
      'start': TimeOfDay(hour: 11, minute: 0),
      'end': TimeOfDay(hour: 16, minute: 59),
    },
    'Dinner': {
      'start': TimeOfDay(hour: 17, minute: 0),
      'end': TimeOfDay(hour: 22, minute: 0),
    },
  };

  List<TimeOfDay> get _timeSlots {
    final range = _mealSlots[_mealType];
    if (range == null) return [];
    final start = range['start']!;
    final end = range['end']!;
    final slots = <TimeOfDay>[];
    var cur = start;
    while (cur.hour * 60 + cur.minute <= end.hour * 60 + end.minute) {
      slots.add(cur);
      final mins = cur.hour * 60 + cur.minute + 30;
      cur = TimeOfDay(hour: mins ~/ 60, minute: mins % 60);
    }
    return slots;
  }

  String _fmt(TimeOfDay t) {
    final dt = DateTime(2000, 1, 1, t.hour, t.minute);
    return DateFormat.jm().format(dt);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _locationCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 10),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey[300],
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          _buildStepBar(),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0.08, 0),
                      end: Offset.zero,
                    ).animate(anim),
                    child: child,
                  ),
                ),
                child: KeyedSubtree(key: ValueKey(_step), child: _buildStep()),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepBar() {
    const labels = ['Name', 'Items', 'Time', 'Location'];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      child: Row(
        children: List.generate(4, (i) {
          final active = i == _step;
          final done = i < _step;
          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: i < 3 ? 6 : 0),
              child: Column(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    height: 4,
                    decoration: BoxDecoration(
                      color: (done || active)
                          ? const Color(0xFFFF7B39)
                          : Colors.grey[200],
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    labels[i],
                    style: GoogleFonts.poppins(
                      fontSize: 10,
                      fontWeight: active ? FontWeight.w700 : FontWeight.normal,
                      color: active
                          ? const Color(0xFFFF7B39)
                          : done
                          ? Colors.grey[600]
                          : Colors.grey[400],
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildStep() {
    switch (_step) {
      case 0:
        return _buildNameStep();
      case 1:
        return _buildItemsStep();
      case 2:
        return _buildTimeStep();
      case 3:
        return _buildLocationStep();
      default:
        return const SizedBox.shrink();
    }
  }

  // ── Step 0: Preset Name ───────────────────────
  Widget _buildNameStep() {
    final atLimit = widget.existingPresets.length >= 4;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Create New Preset',
          style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          'Presets save your favourite item list, meal type and time. You enter the delivery location each time you use a preset.',
          style: GoogleFonts.poppins(fontSize: 13, color: Colors.grey[600]),
        ),
        if (atLimit) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.orange[50],
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.orange[200]!),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 18,
                  color: Colors.orange[700],
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'You already have 4 presets. Delete one before creating a new one.',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: Colors.orange[800],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        TextFormField(
          controller: _nameCtrl,
          autofocus: true,
          maxLength: 30,
          decoration: InputDecoration(
            labelText: 'Preset Name',
            hintText: 'e.g., My Weekly Lunch',
            prefixIcon: const Icon(Icons.bookmark_outlined),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        _navRow(
          onBack: null,
          onNext: (!atLimit && _nameCtrl.text.trim().isNotEmpty)
              ? () => setState(() => _step = 1)
              : null,
          nextLabel: 'Next: Items',
        ),
      ],
    );
  }

  // ── Step 1: Item Menu ─────────────────────────
  Widget _buildItemsStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Choose Items',
          style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          'Each preset has its own isolated item list — nothing is shared with other presets or orders.',
          style: GoogleFonts.poppins(fontSize: 13, color: Colors.grey[600]),
        ),
        const SizedBox(height: 12),
        // Live cart summary bar
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          child: _presetCart.items.isNotEmpty
              ? Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF8F5),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFFFF7B39).withOpacity(0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.shopping_cart_outlined,
                        size: 16,
                        color: Color(0xFFFF7B39),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${_presetCart.totalItems} item${_presetCart.totalItems == 1 ? '' : 's'} selected  •  BND ${_presetCart.totalPrice.toStringAsFixed(2)}',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFFFF7B39),
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : const SizedBox.shrink(),
        ),
        FutureBuilder<List<MenuItem>>(
          future: widget.menuItemsFuture,
          builder: (ctx, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final items = snap.data ?? createDefaultMenuItems();

            // Featured items (admin-controlled via isFeatured flag in Firestore)
            final featured = items.where((i) => i.isFeatured).toList();

            // Per-category grouping
            final grouped = <String, List<MenuItem>>{};
            for (final item in items) {
              grouped.putIfAbsent(item.category, () => []).add(item);
            }
            const preferred = ['Meals', 'Sides', 'Beverages', 'Desserts'];
            final keys = [
              ...preferred.where(grouped.containsKey),
              ...grouped.keys.where((k) => !preferred.contains(k)),
            ];

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Featured section ──────────────────────────
                if (featured.isNotEmpty) ...[
                  _buildCategoryHeader(
                    '⭐  Featured',
                    color: const Color(0xFFFF7B39),
                  ),
                  const SizedBox(height: 8),
                  ...featured.map((mi) => _buildMenuItemTile(mi)),
                  _buildDotDivider(),
                ],
                // ── Per-category sections ─────────────────────
                ...keys.asMap().entries.map((entry) {
                  final isLast = entry.key == keys.length - 1;
                  final cat = entry.value;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildCategoryHeader(cat),
                      const SizedBox(height: 8),
                      ...grouped[cat]!.map((mi) => _buildMenuItemTile(mi)),
                      if (!isLast) _buildDotDivider(),
                    ],
                  );
                }),
              ],
            );
          },
        ),
        const SizedBox(height: 24),
        _navRow(
          onBack: () => setState(() => _step = 0),
          onNext: _presetCart.items.isNotEmpty
              ? () => setState(() => _step = 2)
              : null,
          nextLabel: 'Next: Time',
        ),
      ],
    );
  }

  Widget _buildCategoryHeader(String label, {Color? color}) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 2),
      child: Row(
        children: [
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: color ?? Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDotDivider() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: List.generate(
          40,
          (_) => Expanded(
            child: Container(
              height: 1.5,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMenuItemTile(MenuItem menuItem) {
    final existing = _presetCart.items
        .where((ci) => ci.item.title == menuItem.title)
        .firstOrNull;
    final qty = existing?.quantity ?? 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: qty > 0 ? const Color(0xFFFFF8F5) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: qty > 0
              ? const Color(0xFFFF7B39).withOpacity(0.5)
              : Colors.grey[200]!,
          width: qty > 0 ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Image thumbnail
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: menuItem.imageUrl != null && menuItem.imageUrl!.isNotEmpty
                ? Image.network(
                    menuItem.imageUrl!,
                    width: 60,
                    height: 60,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                        _buildImagePlaceholder(menuItem),
                  )
                : _buildImagePlaceholder(menuItem),
          ),
          const SizedBox(width: 12),
          // Title + description + price
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  menuItem.title,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (menuItem.description != null &&
                    menuItem.description!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    menuItem.description!,
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      color: Colors.grey[500],
                      height: 1.3,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  'BND ${menuItem.price.toStringAsFixed(2)}',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFFFF7B39),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Qty controls
          if (qty == 0)
            GestureDetector(
              onTap: () => setState(() => _presetCart.addItem(menuItem)),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF7B39),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Add',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            )
          else
            Row(
              children: [
                _qtyBtn(Icons.remove, () {
                  setState(() {
                    if (qty > 1) {
                      _presetCart.updateQuantity(menuItem.title, qty - 1);
                    } else {
                      _presetCart.removeItem(menuItem.title);
                    }
                  });
                }),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    '$qty',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ),
                _qtyBtn(
                  Icons.add,
                  () => setState(() => _presetCart.addItem(menuItem)),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _qtyBtn(IconData icon, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: Colors.grey[100],
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Icon(icon, size: 16),
    ),
  );

  Widget _buildImagePlaceholder(MenuItem item) {
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        color: Colors.grey[100],
        borderRadius: BorderRadius.circular(8),
      ),
      child: Center(child: Icon(item.icon, size: 28, color: Colors.grey[400])),
    );
  }

  // ── Step 2: Meal Type + Time ──────────────────
  Widget _buildTimeStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Meal Type & Time',
          style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          'Choose the meal period and delivery time saved with this preset.',
          style: GoogleFonts.poppins(fontSize: 13, color: Colors.grey[600]),
        ),
        const SizedBox(height: 16),
        Text(
          'Meal Type',
          style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          children: _mealSlots.keys.map((mt) {
            final sel = _mealType == mt;
            return ChoiceChip(
              label: Text(mt),
              selected: sel,
              selectedColor: const Color(0xFFFF7B39),
              backgroundColor: Colors.white,
              labelStyle: GoogleFonts.poppins(
                color: sel ? Colors.white : Colors.black87,
              ),
              onSelected: (_) => setState(() {
                _mealType = mt;
                _time = _mealSlots[mt]!['start']!;
              }),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),
        Text(
          'Delivery Time',
          style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _timeSlots.map((slot) {
            final sel = _time.hour == slot.hour && _time.minute == slot.minute;
            return ChoiceChip(
              label: Text(_fmt(slot)),
              selected: sel,
              selectedColor: const Color(0xFFFF7B39),
              backgroundColor: Colors.grey[100],
              labelStyle: GoogleFonts.poppins(
                color: sel ? Colors.white : Colors.black87,
              ),
              onSelected: (_) => setState(() => _time = slot),
            );
          }).toList(),
        ),
        const SizedBox(height: 20),
        _navRow(
          onBack: () => setState(() => _step = 1),
          onNext: () => setState(() => _step = 3),
          nextLabel: 'Next: Location',
        ),
      ],
    );
  }

  // ── Step 3: Location ──────────────────────────
  Widget _buildLocationStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Default Location',
          style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          'This is saved as the default delivery address for the preset. You can change it each time you use it.',
          style: GoogleFonts.poppins(fontSize: 13, color: Colors.grey[600]),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _locationCtrl,
          autofocus: true,
          maxLines: 2,
          decoration: InputDecoration(
            labelText: 'Delivery Address',
            hintText: 'e.g., Block A, Room 12, Campus East',
            prefixIcon: const Icon(Icons.location_on_outlined),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 20),
        // Summary card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF8F5),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFFF7B39).withOpacity(0.3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Preset Summary',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFFFF7B39),
                ),
              ),
              const SizedBox(height: 8),
              _summaryRow(Icons.bookmark_outlined, _nameCtrl.text.trim()),
              _summaryRow(
                Icons.shopping_cart_outlined,
                '${_presetCart.totalItems} items  •  BND ${_presetCart.totalPrice.toStringAsFixed(2)}',
              ),
              _summaryRow(Icons.restaurant_outlined, _mealType),
              _summaryRow(Icons.access_time_outlined, _fmt(_time)),
            ],
          ),
        ),
        const SizedBox(height: 20),
        _navRow(
          onBack: () => setState(() => _step = 2),
          onNext: _locationCtrl.text.trim().isNotEmpty ? _submit : null,
          nextLabel: 'Save Preset',
          nextIcon: Icons.bookmark,
          isLastStep: true,
        ),
      ],
    );
  }

  Widget _summaryRow(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      children: [
        Icon(icon, size: 14, color: const Color(0xFFFF7B39)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.poppins(fontSize: 12, color: Colors.grey[800]),
          ),
        ),
      ],
    ),
  );

  // ── Navigation row ────────────────────────────
  Widget _navRow({
    VoidCallback? onBack,
    VoidCallback? onNext,
    required String nextLabel,
    IconData? nextIcon,
    bool isLastStep = false,
  }) {
    return Row(
      children: [
        if (onBack != null) ...[
          OutlinedButton.icon(
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back, size: 16),
            label: const Text('Back'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: ElevatedButton.icon(
            onPressed: onNext,
            icon: Icon(
              nextIcon ?? (isLastStep ? Icons.save : Icons.arrow_forward),
              size: 16,
              color: Colors.white,
            ),
            label: Text(
              nextLabel,
              style: GoogleFonts.poppins(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF7B39),
              disabledBackgroundColor: Colors.grey[300],
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _submit() {
    widget.onSavePreset(
      _nameCtrl.text.trim(),
      _mealType,
      _time,
      _locationCtrl.text.trim(),
      _presetCart,
    );
    Navigator.pop(context);
  }
}
