import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:logger/logger.dart';
import '../scaling_utils.dart';
import 'quick_order.dart';
import 'package:packed42/domain/models/weekly_order_model.dart';
import 'package:packed42/core/date_time_provider.dart';
import 'menubook.dart';
import 'scheduled_picker.dart';

final logger = Logger();

class Menu extends StatefulWidget {
  final String userId;
  final Future<void> Function(int index)? onItemAdded;

  const Menu({super.key, required this.userId, this.onItemAdded});

  @override
  State<Menu> createState() => _MenuState();
}

class _MenuState extends State<Menu> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadUserOrders();
    });
  }

  Future<void> _loadUserOrders() async {
    final weeklyOrders = Provider.of<WeeklyOrderModel>(context, listen: false);
    await weeklyOrders.loadOrdersFromFirestore(widget.userId);
  }

  @override
  Widget build(BuildContext context) {
    // Initialize scaling utils with current context
    ScalingUtils.initializeWithContext(context);

    return FutureBuilder<List<MenuItem>>(
      future: fetchMenuItems(), // Use the imported function
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            backgroundColor: Color(0xFFF5F5F5),
            body: Center(child: CircularProgressIndicator()),
          );
        } else if (snapshot.hasError) {
          logger.e('Error fetching menu items: ${snapshot.error}');
          return Scaffold(
            backgroundColor: const Color(0xFFF5F5F5),
            body: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Error loading menu: ${snapshot.error}',
                    style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(14.0),
                    ),
                  ),
                  SizedBox(height: ScalingUtils.getResponsiveDimension(16.0)),
                  ElevatedButton(
                    onPressed: () => setState(() {}),
                    child: Text(
                      'Retry',
                      style: GoogleFonts.poppins(
                        fontSize: ScalingUtils.getResponsiveFontSize(14.0),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        } else if (!snapshot.hasData || snapshot.data!.isEmpty) {
          logger.w('No menu items available');
          return Scaffold(
            backgroundColor: const Color(0xFFF5F5F5),
            body: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'No menu items available',
                    style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(14.0),
                    ),
                  ),
                  SizedBox(height: ScalingUtils.getResponsiveDimension(16.0)),
                  ElevatedButton(
                    onPressed: () => setState(() {}),
                    child: Text(
                      'Retry',
                      style: GoogleFonts.poppins(
                        fontSize: ScalingUtils.getResponsiveFontSize(14.0),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        final menuItems = snapshot.data!;

        return Scaffold(
          backgroundColor: const Color(0xFFF5F5F5),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.only(
                top: ScalingUtils.getResponsiveDimension(14.0),
                left: ScalingUtils.getResponsiveDimension(24.0),
                right: ScalingUtils.getResponsiveDimension(24.0),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Food Menu",
                    style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(40.0),
                      fontWeight: FontWeight.w500,
                    ),
                    semanticsLabel: 'Food Menu',
                  ),
                  SizedBox(height: ScalingUtils.getResponsiveDimension(4.0)),
                  Text(
                    "Explore our delicious offerings",
                    style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(18.0),
                      color: const Color.fromARGB(255, 64, 63, 63),
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                  SizedBox(height: ScalingUtils.getResponsiveDimension(16.0)),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _buildNavigationButton(
                        context: context,
                        label: 'Quick Order',
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => QuickOrder(
                                items: menuItems,
                                userId: widget.userId,
                                onItemAdded: widget.onItemAdded,
                              ),
                            ),
                          );
                        },
                      ),
                      SizedBox(
                        width: ScalingUtils.getResponsiveDimension(12.0),
                      ),
                      _buildNavigationButton(
                        context: context,
                        label: 'Scheduled Order',
                        onPressed: () async {
                          final isGuest = await _isGuestUser();
                          if (isGuest) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Scheduled orders are only available for registered users',
                                ),
                              ),
                            );
                            return;
                          }
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  SchedulePicker(userId: widget.userId),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  SizedBox(height: ScalingUtils.getResponsiveDimension(24.0)),
                  Consumer<WeeklyOrderModel>(
                    builder: (context, weeklyOrders, child) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildWeekCategories(
                            context,
                            weeklyOrders,
                            menuItems,
                          ),
                          SizedBox(
                            height: ScalingUtils.getResponsiveDimension(24.0),
                          ),
                          _buildTodayOrders(context, weeklyOrders),
                          SizedBox(
                            height: ScalingUtils.getResponsiveDimension(24.0),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildNavigationButton({
    required BuildContext context,
    required String label,
    required VoidCallback onPressed,
  }) {
    return Expanded(
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(
            ScalingUtils.getResponsiveDimension(20.0),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withOpacity(0.1),
              spreadRadius: 1,
              blurRadius: 5,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(8.0)),
        child: ElevatedButton(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color.fromARGB(255, 3, 45, 68),
            padding: EdgeInsets.symmetric(
              vertical: ScalingUtils.getResponsiveDimension(14.0),
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(
                ScalingUtils.getResponsiveDimension(12.0),
              ),
            ),
            elevation: 0,
          ),
          child: Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(18.0),
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
            semanticsLabel: label,
          ),
        ),
      ),
    );
  }

  Widget _buildWeekCategories(
    BuildContext context,
    WeeklyOrderModel weeklyOrders,
    List<MenuItem> menuItems,
  ) {
    final dateTimeProvider = Provider.of<DateTimeProvider>(
      context,
      listen: false,
    );
    final now = dateTimeProvider.localNow;

    // Find the Monday that includes the 1st of the month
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

    logger.i('First Monday for month: $firstMonday');

    final weekRanges = <Map<String, dynamic>>[];

    // Generate 4-5 weeks to cover the entire month
    for (int i = 0; i < 4; i++) {
      final weekStart = DateTime(
        firstMonday.year,
        firstMonday.month,
        firstMonday.day,
      ).add(Duration(days: i * 7));

      // Stop if we've moved to the next month and the week doesn't include any current month days
      if (weekStart.month > now.month && i > 0) break;

      final weekEnd = weekStart.add(const Duration(days: 6));

      // Only include weeks that have at least one day in the current month
      if (weekEnd.month < now.month && i > 0) continue;

      final weekNumber = i + 1;
      weekRanges.add({
        'start': weekStart,
        'end': weekEnd,
        'label':
            '${DateFormat('d MMM').format(weekStart)} - '
            '${DateFormat('d MMM').format(weekEnd)} (Week $weekNumber)',
      });
    }

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: ScalingUtils.getResponsiveDimension(16.0),
        vertical: ScalingUtils.getResponsiveDimension(16.0),
      ),
      decoration: BoxDecoration(
        color: const Color.fromARGB(255, 255, 255, 255),
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(20.0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Weekly Order Summary',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(22.0),
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
            semanticsLabel: 'Weekly Order Summary',
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(16.0)),
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('users')
                .doc(widget.userId)
                .collection('orders')
                .where(
                  'date',
                  isGreaterThanOrEqualTo: firstDayOfMonth.toIso8601String(),
                )
                .where(
                  'status',
                  whereIn: [
                    'pending',
                    'confirmed',
                    'preparing',
                    'out_for_delivery',
                  ],
                ) // Only active orders
                .orderBy('date')
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return Center(child: CircularProgressIndicator());
              }

              if (snapshot.hasError) {
                return Center(
                  child: Text(
                    'Error loading orders',
                    style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(14.0),
                    ),
                  ),
                );
              }

              final scheduledOrders = snapshot.data?.docs ?? [];

              return ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: weekRanges.length,
                itemBuilder: (context, index) {
                  final week = weekRanges[index];
                  final weekStart = week['start'] as DateTime;
                  final weekEnd = week['end'] as DateTime;
                  final weekLabel = week['label'] as String;

                  // Filter orders for this week
                  final weekOrders = scheduledOrders.where((doc) {
                    final orderData = doc.data() as Map<String, dynamic>;
                    final orderDate = DateTime.parse(orderData['date']);
                    return orderDate.isAfter(
                          weekStart.subtract(const Duration(days: 1)),
                        ) &&
                        orderDate.isBefore(
                          weekEnd.add(const Duration(days: 1)),
                        );
                  }).toList();

                  final totalScheduledPrice = weekOrders.fold(0.0, (sum, doc) {
                    final orderData = doc.data() as Map<String, dynamic>;
                    return sum + (orderData['totalPrice'] ?? 0.0);
                  });

                  final totalItems = weekOrders.fold(0, (sum, doc) {
                    final orderData = doc.data() as Map<String, dynamic>;
                    final items = orderData['items'] as List? ?? [];
                    return sum + items.length;
                  });

                  final orderDays =
                      weekOrders
                          .map((doc) {
                            final orderData =
                                doc.data() as Map<String, dynamic>;
                            final orderDate = DateTime.parse(orderData['date']);
                            return DateTime(
                              orderDate.year,
                              orderDate.month,
                              orderDate.day,
                            );
                          })
                          .toSet()
                          .toList()
                        ..sort((a, b) => a.compareTo(b));

                  final mealCounts = {'Breakfast': 0, 'Lunch': 0, 'Dinner': 0};
                  final statusCounts = {
                    'pending': 0,
                    'confirmed': 0,
                    'delivered': 0,
                    'preparing': 0,
                    'out_for_delivery': 0,
                  };

                  for (var doc in weekOrders) {
                    final orderData = doc.data() as Map<String, dynamic>;
                    final meal =
                        orderData['mealType']?.toString() ??
                        _getMealTypeFromTime(
                          orderData['time']?.toString() ?? '12:00 PM',
                        );
                    final status = orderData['status']?.toString() ?? 'pending';

                    if (mealCounts.containsKey(meal)) {
                      mealCounts[meal] = mealCounts[meal]! + 1;
                    }
                    if (statusCounts.containsKey(status)) {
                      statusCounts[status] = statusCounts[status]! + 1;
                    }
                  }

                  final hasUpcomingOrders = weekOrders.any((doc) {
                    final orderData = doc.data() as Map<String, dynamic>;
                    final orderDate = DateTime.parse(orderData['date']);
                    return orderDate.isAfter(now);
                  });
                  final hasOrders = weekOrders.isNotEmpty;

                  // Group orders by day
                  final ordersByDay = <DateTime, List<QueryDocumentSnapshot>>{};
                  for (var doc in weekOrders) {
                    final orderData = doc.data() as Map<String, dynamic>;
                    final orderDate = DateTime.parse(orderData['date']);
                    final dayKey = DateTime(
                      orderDate.year,
                      orderDate.month,
                      orderDate.day,
                    );
                    ordersByDay.putIfAbsent(dayKey, () => []).add(doc);
                  }

                  return Card(
                    color: Colors.white,
                    elevation: hasOrders ? 4 : 2,
                    margin: EdgeInsets.only(
                      bottom: ScalingUtils.getResponsiveDimension(16.0),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        ScalingUtils.getResponsiveDimension(12.0),
                      ),
                    ),
                    child: ExpansionTile(
                      title: Text(
                        weekLabel,
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(17.0),
                          fontWeight: FontWeight.w600,
                          color: hasOrders
                              ? const Color.fromARGB(255, 255, 123, 57)
                              : Colors.black87,
                        ),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            hasOrders
                                ? 'Total: BND ${totalScheduledPrice.toStringAsFixed(2)} | $totalItems items'
                                : 'No orders scheduled',
                            style: GoogleFonts.poppins(
                              fontSize: ScalingUtils.getResponsiveFontSize(
                                16.0,
                              ),
                              color: hasOrders
                                  ? Colors.grey[700]
                                  : Colors.grey[500],
                            ),
                          ),
                          if (hasOrders)
                            Text(
                              'Status: ${_getStatusSummary(statusCounts)}',
                              style: GoogleFonts.poppins(
                                fontSize: ScalingUtils.getResponsiveFontSize(
                                  10.0,
                                ),
                                color: Colors.grey[600],
                              ),
                            ),
                        ],
                      ),
                      leading: Icon(
                        size: ScalingUtils.getResponsiveDimension(24.0),
                        hasOrders ? Icons.event_available : Icons.event_busy,
                        color: hasOrders
                            ? const Color.fromARGB(255, 255, 123, 57)
                            : Colors.grey[500],
                      ),
                      trailing: hasOrders
                          ? Icon(
                              hasUpcomingOrders
                                  ? Icons.access_time
                                  : Icons.check_circle,
                              color: hasUpcomingOrders
                                  ? Colors.blue
                                  : Colors.green,
                              size: ScalingUtils.getResponsiveDimension(20.0),
                            )
                          : null,
                      children: hasOrders
                          ? [
                              Padding(
                                padding: EdgeInsets.all(
                                  ScalingUtils.getResponsiveDimension(16.0),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // Status Overview
                                    Text(
                                      'Status Overview',
                                      style: GoogleFonts.poppins(
                                        fontSize:
                                            ScalingUtils.getResponsiveFontSize(
                                              14.0,
                                            ),
                                        fontWeight: FontWeight.w600,
                                        color: Colors.black87,
                                      ),
                                    ),
                                    SizedBox(
                                      height:
                                          ScalingUtils.getResponsiveDimension(
                                            8.0,
                                          ),
                                    ),
                                    Wrap(
                                      spacing:
                                          ScalingUtils.getResponsiveDimension(
                                            8.0,
                                          ),
                                      runSpacing:
                                          ScalingUtils.getResponsiveDimension(
                                            4.0,
                                          ),
                                      children: [
                                        if (statusCounts['pending']! > 0)
                                          _buildStatusChip(
                                            'Pending',
                                            statusCounts['pending']!,
                                            Colors.orange,
                                          ),
                                        if (statusCounts['confirmed']! > 0)
                                          _buildStatusChip(
                                            'Confirmed',
                                            statusCounts['confirmed']!,
                                            Colors.blue,
                                          ),
                                        if (statusCounts['preparing']! > 0)
                                          _buildStatusChip(
                                            'Preparing',
                                            statusCounts['preparing']!,
                                            Colors.purple,
                                          ),
                                        if (statusCounts['out_for_delivery']! >
                                            0)
                                          _buildStatusChip(
                                            'Out for Delivery',
                                            statusCounts['out_for_delivery']!,
                                            Colors.deepPurple,
                                          ),
                                        if (statusCounts['delivered']! > 0)
                                          _buildStatusChip(
                                            'Delivered',
                                            statusCounts['delivered']!,
                                            Colors.green,
                                          ),
                                      ],
                                    ),
                                    SizedBox(
                                      height:
                                          ScalingUtils.getResponsiveDimension(
                                            16.0,
                                          ),
                                    ),
                                    Text(
                                      'Summary',
                                      style: GoogleFonts.poppins(
                                        fontSize:
                                            ScalingUtils.getResponsiveFontSize(
                                              14.0,
                                            ),
                                        fontWeight: FontWeight.w600,
                                        color: Colors.black87,
                                      ),
                                    ),
                                    SizedBox(
                                      height:
                                          ScalingUtils.getResponsiveDimension(
                                            8.0,
                                          ),
                                    ),
                                    Text(
                                      'Total Items: $totalItems',
                                      style: GoogleFonts.poppins(
                                        fontSize:
                                            ScalingUtils.getResponsiveFontSize(
                                              14.0,
                                            ),
                                        color: Colors.grey[700],
                                      ),
                                    ),
                                    Text(
                                      'Total Price: BND ${totalScheduledPrice.toStringAsFixed(2)}',
                                      style: GoogleFonts.poppins(
                                        fontSize:
                                            ScalingUtils.getResponsiveFontSize(
                                              14.0,
                                            ),
                                        color: Colors.grey[700],
                                      ),
                                    ),
                                    Text(
                                      'Days with Orders: ${orderDays.length}',
                                      style: GoogleFonts.poppins(
                                        fontSize:
                                            ScalingUtils.getResponsiveFontSize(
                                              14.0,
                                            ),
                                        color: Colors.grey[700],
                                      ),
                                    ),
                                    Text(
                                      'Meal Breakdown: \nBreakfast: ${mealCounts['Breakfast']}, '
                                      '\nLunch: ${mealCounts['Lunch']}, \nDinner: ${mealCounts['Dinner']}',
                                      style: GoogleFonts.poppins(
                                        fontSize:
                                            ScalingUtils.getResponsiveFontSize(
                                              14.0,
                                            ),
                                        color: Colors.grey[700],
                                      ),
                                    ),
                                    if (hasUpcomingOrders)
                                      Text(
                                        'Upcoming: ${weekOrders.where((doc) {
                                          final orderData = doc.data() as Map<String, dynamic>;
                                          final orderDate = DateTime.parse(orderData['date']);
                                          return orderDate.isAfter(now);
                                        }).length} orders',
                                        style: GoogleFonts.poppins(
                                          fontSize:
                                              ScalingUtils.getResponsiveFontSize(
                                                14.0,
                                              ),
                                          color: Colors.blue,
                                        ),
                                      ),
                                    SizedBox(
                                      height:
                                          ScalingUtils.getResponsiveDimension(
                                            16.0,
                                          ),
                                    ),
                                    Text(
                                      'Orders by Day',
                                      style: GoogleFonts.poppins(
                                        fontSize:
                                            ScalingUtils.getResponsiveFontSize(
                                              16.0,
                                            ),
                                        fontWeight: FontWeight.w600,
                                        color: Colors.black87,
                                      ),
                                    ),
                                    SizedBox(
                                      height:
                                          ScalingUtils.getResponsiveDimension(
                                            8.0,
                                          ),
                                    ),
                                    SizedBox(
                                      height:
                                          ScalingUtils.getResponsiveDimension(
                                            100.0,
                                          ),
                                      child: ListView.builder(
                                        scrollDirection: Axis.horizontal,
                                        itemCount: orderDays.length,
                                        itemBuilder: (context, dayIndex) {
                                          final day = orderDays[dayIndex];
                                          final dayOrders = ordersByDay[day]!;
                                          final dayTotalItems = dayOrders.fold(
                                            0,
                                            (sum, doc) {
                                              final orderData =
                                                  doc.data()
                                                      as Map<String, dynamic>;
                                              final items =
                                                  orderData['items'] as List? ??
                                                  [];
                                              return sum + items.length;
                                            },
                                          );
                                          final dayTotalPrice = dayOrders.fold(
                                            0.0,
                                            (sum, doc) {
                                              final orderData =
                                                  doc.data()
                                                      as Map<String, dynamic>;
                                              return sum +
                                                  (orderData['totalPrice'] ??
                                                      0.0);
                                            },
                                          );
                                          final isUpcoming = day.isAfter(
                                            DateTime(
                                              now.year,
                                              now.month,
                                              now.day,
                                            ),
                                          );

                                          return Container(
                                            width:
                                                ScalingUtils.getResponsiveDimension(
                                                  140.0,
                                                ),
                                            margin: EdgeInsets.only(
                                              right:
                                                  ScalingUtils.getResponsiveDimension(
                                                    8.0,
                                                  ),
                                            ),
                                            padding: EdgeInsets.all(
                                              ScalingUtils.getResponsiveDimension(
                                                8.0,
                                              ),
                                            ),
                                            decoration: BoxDecoration(
                                              color: isUpcoming
                                                  ? Colors.blue.withOpacity(0.1)
                                                  : Colors.green.withOpacity(
                                                      0.1,
                                                    ),
                                              borderRadius: BorderRadius.circular(
                                                ScalingUtils.getResponsiveDimension(
                                                  8.0,
                                                ),
                                              ),
                                              border: Border.all(
                                                color: isUpcoming
                                                    ? Colors.blue
                                                    : Colors.green,
                                                width: 1,
                                              ),
                                            ),
                                            child: Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  DateFormat(
                                                    'EEE, MMM d',
                                                  ).format(day),
                                                  style: GoogleFonts.poppins(
                                                    fontSize:
                                                        ScalingUtils.getResponsiveFontSize(
                                                          14.0,
                                                        ),
                                                    fontWeight: FontWeight.w600,
                                                    color: Colors.black87,
                                                  ),
                                                ),
                                                Text(
                                                  'Items: $dayTotalItems',
                                                  style: GoogleFonts.poppins(
                                                    fontSize:
                                                        ScalingUtils.getResponsiveFontSize(
                                                          12.0,
                                                        ),
                                                    color: Colors.grey[700],
                                                  ),
                                                ),
                                                Text(
                                                  'BND ${dayTotalPrice.toStringAsFixed(2)}',
                                                  style: GoogleFonts.poppins(
                                                    fontSize:
                                                        ScalingUtils.getResponsiveFontSize(
                                                          12.0,
                                                        ),
                                                    color: Colors.grey[700],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                    SizedBox(
                                      height:
                                          ScalingUtils.getResponsiveDimension(
                                            16.0,
                                          ),
                                    ),
                                    // NEW: Edit Orders Button
                                    if (hasUpcomingOrders)
                                      Center(
                                        child: ElevatedButton(
                                          onPressed: () {
                                            _showEditOrdersDialog(
                                              context,
                                              weekOrders,
                                              menuItems,
                                              weekLabel,
                                            );
                                          },
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor:
                                                const Color.fromARGB(
                                                  255,
                                                  233,
                                                  96,
                                                  17,
                                                ),
                                            padding: EdgeInsets.symmetric(
                                              horizontal:
                                                  ScalingUtils.getResponsiveDimension(
                                                    24.0,
                                                  ),
                                              vertical:
                                                  ScalingUtils.getResponsiveDimension(
                                                    12.0,
                                                  ),
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(
                                                ScalingUtils.getResponsiveDimension(
                                                  12.0,
                                                ),
                                              ),
                                            ),
                                          ),
                                          child: Text(
                                            'Edit Week Orders',
                                            style: GoogleFonts.poppins(
                                              fontSize:
                                                  ScalingUtils.getResponsiveFontSize(
                                                    14.0,
                                                  ),
                                              fontWeight: FontWeight.w600,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ]
                          : [],
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }

  // NEW: Function to show edit orders dialog
  void _showEditOrdersDialog(
    BuildContext context,
    List<QueryDocumentSnapshot> weekOrders,
    List<MenuItem> menuItems,
    String weekLabel,
  ) {
    final upcomingOrders = weekOrders.where((doc) {
      final orderData = doc.data() as Map<String, dynamic>;
      final orderDate = DateTime.parse(orderData['date']);
      final now = Provider.of<DateTimeProvider>(
        context,
        listen: false,
      ).localNow;
      return orderDate.isAfter(now);
    }).toList();

    if (upcomingOrders.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No upcoming orders to edit in this week'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Edit Orders - $weekLabel',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(16.0),
            fontWeight: FontWeight.w600,
          ),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: upcomingOrders.length,
            itemBuilder: (context, index) {
              final doc = upcomingOrders[index];
              final orderData = doc.data() as Map<String, dynamic>;
              final orderId = doc.id;
              final orderDate = DateTime.parse(orderData['date']);
              final items = orderData['items'] as List<dynamic>;
              final mealType = orderData['mealType'] ?? 'Lunch';
              final location = orderData['location'] ?? 'Unknown Location';
              final time = orderData['time'] ?? '12:00 PM';

              return Card(
                margin: EdgeInsets.only(
                  bottom: ScalingUtils.getResponsiveDimension(8.0),
                ),
                child: ListTile(
                  title: Text(
                    DateFormat('EEE, MMM d').format(orderDate),
                    style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(14.0),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$mealType • $time • $location',
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(12.0),
                        ),
                      ),
                      Text(
                        '${items.length} item(s)',
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(12.0),
                        ),
                      ),
                      Text(
                        'BND ${(orderData['totalPrice'] ?? 0.0).toStringAsFixed(2)}',
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(12.0),
                          color: Colors.green,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: Icon(
                          Icons.edit,
                          color: Colors.blue,
                          size: ScalingUtils.getResponsiveDimension(20.0),
                        ),
                        onPressed: () {
                          Navigator.pop(context); // Close the dialog
                          _editOrder(context, doc, menuItems);
                        },
                        tooltip: 'Edit Order',
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.delete,
                          color: Colors.red,
                          size: ScalingUtils.getResponsiveDimension(20.0),
                        ),
                        onPressed: () {
                          _confirmDeleteOrder(
                            context,
                            orderId,
                            orderDate,
                            mealType,
                          );
                        },
                        tooltip: 'Delete Order',
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Close',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(14.0),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // NEW: Function to edit individual order
  void _editOrder(
    BuildContext context,
    QueryDocumentSnapshot doc,
    List<MenuItem> menuItems,
  ) {
    // Navigate to ScheduledOrder with pre-filled data
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SchedulePicker(userId: widget.userId),
      ),
    );
  }

  // NEW: Function to confirm and delete order
  void _confirmDeleteOrder(
    BuildContext context,
    String orderId,
    DateTime orderDate,
    String mealType,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Confirm Deletion',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(16.0),
          ),
        ),
        content: Text(
          'Are you sure you want to delete your $mealType order for '
          '${DateFormat('EEE, MMM d').format(orderDate)}?',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(14.0),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'Cancel',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(14.0),
              ),
            ),
          ),
          TextButton(
            onPressed: () async {
              try {
                await _deleteOrderFromFirebase(orderId, widget.userId);
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Order deleted successfully!'),
                    backgroundColor: Colors.green,
                  ),
                );
                // Reload the orders
                _loadUserOrders();
                setState(() {});
              } catch (e) {
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Failed to delete order: ${e.toString()}'),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            },
            child: Text(
              'Delete',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(14.0),
                color: Colors.red,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // NEW: Function to delete order from Firebase
  Future<void> _deleteOrderFromFirebase(String orderId, String userId) async {
    try {
      final batch = FirebaseFirestore.instance.batch();

      // Delete from user's orders collection
      final userOrderRef = FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('orders')
          .doc(orderId);
      batch.delete(userOrderRef);

      // Delete from main orders collection
      final mainOrderRef = FirebaseFirestore.instance
          .collection('orders')
          .doc(orderId);
      batch.delete(mainOrderRef);

      await batch.commit();
    } catch (e) {
      print('Error deleting order from Firebase: $e');
      rethrow;
    }
  }

  Widget _buildStatusChip(String status, int count, Color color) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: ScalingUtils.getResponsiveDimension(8.0),
        vertical: ScalingUtils.getResponsiveDimension(4.0),
      ),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(12.0),
        ),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: ScalingUtils.getResponsiveDimension(8.0),
            height: ScalingUtils.getResponsiveDimension(8.0),
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          SizedBox(width: ScalingUtils.getResponsiveDimension(4.0)),
          Text(
            '$status: $count',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(10.0),
              color: color,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  String _getStatusSummary(Map<String, int> statusCounts) {
    final parts = <String>[];
    if (statusCounts['pending']! > 0) {
      parts.add('${statusCounts['pending']} pending');
    }
    if (statusCounts['confirmed']! > 0) {
      parts.add('${statusCounts['confirmed']} confirmed');
    }
    if (statusCounts['preparing']! > 0) {
      parts.add('${statusCounts['preparing']} preparing');
    }
    if (statusCounts['out_for_delivery']! > 0) {
      parts.add('${statusCounts['out_for_delivery']} out for delivery');
    }
    if (statusCounts['delivered']! > 0) {
      parts.add('${statusCounts['delivered']} delivered');
    }

    return parts.isEmpty ? 'No orders' : parts.join(', ');
  }

  String _getMealTypeFromTime(String time) {
    try {
      final timeParts = time.split(' ');
      final hourMinute = timeParts[0].split(':');
      final hour = int.parse(hourMinute[0]);
      final isPM = timeParts.length > 1 && timeParts[1].toUpperCase() == 'PM';

      final actualHour = isPM && hour != 12 ? hour + 12 : hour;

      if (actualHour >= 6 && actualHour < 11) return 'Breakfast';
      if (actualHour >= 11 && actualHour < 17) return 'Lunch';
      return 'Dinner';
    } catch (e) {
      return 'Unknown';
    }
  }

  Widget _buildTodayOrders(
    BuildContext context,
    WeeklyOrderModel weeklyOrders,
  ) {
    final dateTimeProvider = Provider.of<DateTimeProvider>(
      context,
      listen: false,
    );
    final now = dateTimeProvider.localNow;
    final today = DateTime(now.year, now.month, now.day);

    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userId)
          .collection('orders')
          .where('date', isGreaterThanOrEqualTo: today.toIso8601String())
          .where(
            'date',
            isLessThan: today.add(const Duration(days: 1)).toIso8601String(),
          )
          .where(
            'status',
            whereIn: ['pending', 'confirmed', 'preparing', 'out_for_delivery'],
          )
          .orderBy('date')
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _buildLoadingTodayOrders();
        }

        if (snapshot.hasError) {
          return _buildErrorTodayOrders(snapshot.error.toString());
        }

        final todayOrders = snapshot.data?.docs ?? [];

        return Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(
              ScalingUtils.getResponsiveDimension(20.0),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.grey.withOpacity(0.15),
                spreadRadius: 1,
                blurRadius: 7,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16.0)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.today,
                    size: ScalingUtils.getResponsiveDimension(24.0),
                    color: const Color.fromARGB(255, 89, 89, 89),
                  ),
                  SizedBox(width: ScalingUtils.getResponsiveDimension(12.0)),
                  Text(
                    "Today's Active Orders",
                    style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(22.0),
                      fontWeight: FontWeight.w600,
                      color: Color.fromARGB(255, 0, 0, 0),
                    ),
                  ),
                ],
              ),
              SizedBox(height: ScalingUtils.getResponsiveDimension(16.0)),

              if (todayOrders.isEmpty)
                _EmptyOrdersWidget()
              else
                Column(
                  children: [
                    ...todayOrders.map((doc) {
                      final orderData = doc.data() as Map<String, dynamic>;
                      return _buildTodayOrderItem(doc.id, orderData, context);
                    }),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTodayOrderItem(
    String orderId,
    Map<String, dynamic> orderData,
    BuildContext context,
  ) {
    final orderDate = DateTime.parse(orderData['date']);
    final items = orderData['items'] as List<dynamic>? ?? [];
    final totalPrice = orderData['totalPrice'] ?? 0.0;
    final status = orderData['status'] ?? 'pending';
    final mealType = orderData['mealType'] ?? 'Lunch';
    final time = orderData['time'] ?? '12:00 PM';
    final location = orderData['location'] ?? 'Unknown Location';
    final isScheduled = orderData['isScheduled'] ?? false;

    final statusColor = _getStatusColor(status);
    final statusText = _getStatusText(status);

    return Container(
      margin: EdgeInsets.only(
        bottom: ScalingUtils.getResponsiveDimension(12.0),
      ),
      padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(12.0)),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(12.0),
        ),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  '$mealType • $time',
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(16.0),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: ScalingUtils.getResponsiveDimension(8.0),
                  vertical: ScalingUtils.getResponsiveDimension(4.0),
                ),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(
                    ScalingUtils.getResponsiveDimension(8.0),
                  ),
                  border: Border.all(color: statusColor),
                ),
                child: Text(
                  statusText,
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(12.0),
                    fontWeight: FontWeight.w500,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(8.0)),
          Text(
            location,
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(14.0),
              color: Colors.grey[600],
            ),
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(8.0)),
          Text(
            '${items.length} item(s) • BND ${totalPrice.toStringAsFixed(2)}',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(14.0),
              fontWeight: FontWeight.w500,
            ),
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(8.0)),
          if (items.isNotEmpty) ...[
            Text(
              'Items: ${items.map((item) => '${item['title']} (x${item['quantity']})').join(', ')}',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(12.0),
                color: Colors.grey[600],
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          SizedBox(height: ScalingUtils.getResponsiveDimension(8.0)),
          if (isScheduled && _canCancelOrder(orderDate, status))
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => _confirmCancelOrder(
                    context,
                    orderId,
                    orderDate,
                    mealType,
                  ),
                  style: TextButton.styleFrom(foregroundColor: Colors.red),
                  child: Text(
                    'Cancel Order',
                    style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(12.0),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  void _confirmCancelOrder(
    BuildContext context,
    String orderId,
    DateTime orderDate,
    String mealType,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Confirm Cancellation',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(16.0),
          ),
        ),
        content: Text(
          'Are you sure you want to cancel your $mealType order for '
          '${DateFormat('EEE, MMM d').format(orderDate)}?',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(14.0),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'No',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(14.0),
              ),
            ),
          ),
          TextButton(
            onPressed: () async {
              try {
                await _cancelOrderFromFirebase(orderId, widget.userId);
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Order cancelled successfully!'),
                    backgroundColor: Colors.green,
                  ),
                );
              } catch (e) {
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Failed to cancel order: ${e.toString()}'),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            },
            child: Text(
              'Yes, Cancel',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(14.0),
                color: Colors.red,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return Colors.orange;
      case 'confirmed':
        return Colors.blue;
      case 'preparing':
        return Colors.purple;
      case 'out_for_delivery':
        return Colors.deepPurple;
      case 'delivered':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  String _getStatusText(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return 'Pending';
      case 'confirmed':
        return 'Confirmed';
      case 'preparing':
        return 'Preparing';
      case 'out_for_delivery':
        return 'Out for Delivery';
      case 'delivered':
        return 'Delivered';
      default:
        return status;
    }
  }

  bool _canCancelOrder(DateTime orderDate, String status) {
    final now = DateTime.now();
    final orderDateTime = orderDate;
    // Allow cancellation if order is in future and status is not delivered
    return orderDateTime.isAfter(now) && status.toLowerCase() != 'delivered';
  }

  Widget _buildLoadingTodayOrders() {
    return Container(
      padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16.0)),
      child: Center(child: CircularProgressIndicator()),
    );
  }

  Widget _buildErrorTodayOrders(String error) {
    return Container(
      padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16.0)),
      child: Column(
        children: [
          Icon(
            Icons.error_outline,
            color: Colors.red,
            size: ScalingUtils.getResponsiveDimension(40.0),
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(8.0)),
          Text(
            'Error loading today\'s orders',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(14.0),
              color: Colors.red,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _cancelOrderFromFirebase(String orderId, String userId) async {
    try {
      final batch = FirebaseFirestore.instance.batch();

      // Update status to cancelled instead of deleting
      final updateData = {
        'status': 'cancelled',
        'cancelledAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

      // Update in user's orders collection
      final userOrderRef = FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('orders')
          .doc(orderId);
      batch.update(userOrderRef, updateData);

      // Update in main orders collection
      final mainOrderRef = FirebaseFirestore.instance
          .collection('orders')
          .doc(orderId);
      batch.update(mainOrderRef, updateData);

      await batch.commit();
    } catch (e) {
      print('Error cancelling order from Firebase: $e');
      rethrow;
    }
  }

  Future<bool> _isGuestUser() async {
    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userId)
          .get();
      return userDoc.data()?['isGuest'] == true;
    } catch (e) {
      logger.e('Error checking guest status: $e');
      return false;
    }
  }
}

class _EmptyOrdersWidget extends StatelessWidget {
  const _EmptyOrdersWidget();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(height: ScalingUtils.getResponsiveDimension(8.0)),
        Text(
          "No orders for today",
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(16.0),
            color: Colors.grey[600],
          ),
        ),
        SizedBox(height: ScalingUtils.getResponsiveDimension(8.0)),
      ],
    );
  }
}
