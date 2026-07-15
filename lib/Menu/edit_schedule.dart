import 'package:flutter/material.dart';

import 'package:google_fonts/google_fonts.dart';
// Import the scaling utilityimport 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:logger/Logger.dart';
import 'package:packed42/domain/models/weekly_order_model.dart';
import 'package:packed42/core/date_time_provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

final logger = Logger();

class EditSchedule extends StatefulWidget {
  final String date;
  final Map<String, List<WeeklyOrder>> ordersByTime;
  final String userId;

  const EditSchedule({
    super.key,
    required this.date,
    required this.ordersByTime,
    required this.userId,
  });

  @override
  State<EditSchedule> createState() => _EditScheduleState();
}

class _EditScheduleState extends State<EditSchedule> {
  late Map<String, List<WeeklyOrder>> _editedOrders;
  bool _hasChanges = false;

  @override
  void initState() {
    super.initState();
    _editedOrders = {};
    widget.ordersByTime.forEach((time, orders) {
      _editedOrders[time] = orders
          .map(
            (order) => WeeklyOrder(
              id: order.id,
              itemTitle: order.itemTitle,
              price: order.price,
              quantity: order.quantity,
              location: order.location,
              time: order.time,
              date: order.date,
              isScheduled: order.isScheduled,
              createdAt: order.createdAt,
              category: order.category,
              day: order.day,
              items: order.items,
            ),
          )
          .toList();
    });
  }

  // Get the Monday that includes the 1st of the month
  DateTime _getFirstMondayOfMonth(DateTime date) {
    final firstDayOfMonth = DateTime(date.year, date.month, 1);

    if (firstDayOfMonth.weekday == DateTime.monday) {
      return firstDayOfMonth;
    } else {
      // Go back to find the previous Monday
      return firstDayOfMonth.subtract(
        Duration(days: firstDayOfMonth.weekday - DateTime.monday),
      );
    }
  }

  // Get week range based on the new week system (4 weeks only)
  String _getWeekRange(DateTime date) {
    final firstMonday = _getFirstMondayOfMonth(date);

    // Find which week this date belongs to (only 4 weeks)
    // ignore: unused_local_variable
    int weekNumber = 1;
    DateTime weekStart = firstMonday;

    for (int i = 0; i < 4; i++) {
      // Changed from 5 to 4
      final currentWeekStart = firstMonday.add(Duration(days: i * 7));
      final currentWeekEnd = currentWeekStart.add(const Duration(days: 6));

      if (date.isAfter(currentWeekStart.subtract(const Duration(days: 1))) &&
          date.isBefore(currentWeekEnd.add(const Duration(days: 1)))) {
        weekNumber = i + 1;
        weekStart = currentWeekStart;
        break;
      }
    }

    final weekEnd = weekStart.add(const Duration(days: 6));

    final format = DateFormat('d MMM');
    return '${format.format(weekStart)} - ${format.format(weekEnd)}';
  }

  // Get week number based on the new week system (4 weeks only)
  int _getWeekOfMonth(DateTime date) {
    final firstMonday = _getFirstMondayOfMonth(date);

    for (int i = 0; i < 4; i++) {
      // Changed from 5 to 4
      final weekStart = firstMonday.add(Duration(days: i * 7));
      final weekEnd = weekStart.add(const Duration(days: 6));

      if (date.isAfter(weekStart.subtract(const Duration(days: 1))) &&
          date.isBefore(weekEnd.add(const Duration(days: 1)))) {
        return i + 1;
      }
    }

    return 1; // Fallback to week 1 if not found in first 4 weeks
  }

  // Helper method to get month name
  String _getMonthName(DateTime date) {
    return DateFormat('MMMM').format(date);
  }

  @override
  Widget build(BuildContext context) {
    // ignore: unused_local_variable
    final dateTimeProvider = Provider.of<DateTimeProvider>(
      context,
      listen: false,
    );

    // Parse the date string to DateTime
    DateTime parsedDate;
    try {
      final dateFormat = DateFormat('EEE, MMM d');
      parsedDate = dateFormat.parse(widget.date);
    } catch (e) {
      parsedDate = DateTime.now();
    }

    // Get week of month and range using new logic (4 weeks only)
    final weekOfMonth = _getWeekOfMonth(parsedDate);
    final weekRange = _getWeekRange(parsedDate);
    final monthName = _getMonthName(parsedDate);

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: Text(
          'Week $weekOfMonth Orders',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            color: Colors.black,
            fontSize: 18,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: Colors.black,
        actions: [
          if (_hasChanges)
            IconButton(
              icon: Icon(Icons.save, color: Color(0xFFFF7B39)),
              onPressed: _saveChanges,
              tooltip: 'Save Changes',
            ),
        ],
      ),
      body: Column(
        children: [
          // Week Info Header
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.grey.withOpacity(0.1),
                  spreadRadius: 1,
                  blurRadius: 5,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              children: [
                Text(
                  'Week $weekOfMonth of $monthName',
                  style: GoogleFonts.poppins(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFFFF7B39),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  weekRange,
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    color: Colors.grey[700],
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF7B39).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0xFFFF7B39).withOpacity(0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.info_outline,
                        color: Color(0xFFFF7B39),
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Manage your scheduled orders for this week',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            color: Colors.grey[700],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Expanded(child: _buildOrderList()),
        ],
      ),
    );
  }

  Widget _buildOrderList() {
    if (_editedOrders.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.event_available, size: 80, color: Colors.grey[300]),
            const SizedBox(height: 20),
            Text(
              'No Scheduled Orders',
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Text(
                'You haven\'t scheduled any orders for this week yet.',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  color: Colors.grey[500],
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Sort time slots chronologically
    final sortedTimes = _editedOrders.keys.toList()
      ..sort((a, b) {
        final format = DateFormat('h:mm a');
        try {
          final timeA = format.parse(a);
          final timeB = format.parse(b);
          return timeA.hour.compareTo(timeB.hour);
        } catch (e) {
          return a.compareTo(b);
        }
      });

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Scheduled Orders',
          style: GoogleFonts.poppins(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 16),
        ...sortedTimes.map((time) => _buildTimeSlotCard(time)),
      ],
    );
  }

  Widget _buildTimeSlotCard(String time) {
    final orders = _editedOrders[time]!;
    final totalPrice = orders.fold(
      0.0,
      (sum, order) => sum + (order.price * order.quantity),
    );
    final totalItems = orders.fold(0, (sum, order) => sum + order.quantity);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            spreadRadius: 1,
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ExpansionTile(
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: const Color(0xFFFF7B39).withOpacity(0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.schedule, color: Color(0xFFFF7B39), size: 20),
        ),
        title: Text(
          time,
          style: GoogleFonts.poppins(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
        subtitle: Text(
          '$totalItems item${totalItems != 1 ? 's' : ''} • BND ${totalPrice.toStringAsFixed(2)}',
          style: GoogleFonts.poppins(fontSize: 14, color: Colors.grey[600]),
        ),
        trailing: Icon(Icons.expand_more, color: Colors.grey[500]),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                ...orders.asMap().entries.map(
                  (entry) => _buildOrderItem(entry.value, time, entry.key),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrderItem(WeeklyOrder order, String time, int index) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _generateOrderTitle(order),
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _buildInfoChip('Qty: ${order.quantity}'),
                    const SizedBox(width: 8),
                    _buildInfoChip(
                      'BND ${(order.price * order.quantity).toStringAsFixed(2)}',
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(Icons.location_on, size: 14, color: Colors.grey[600]),
                    const SizedBox(width: 4),
                    Text(
                      order.location,
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Column(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFFFF7B39).withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  icon: Icon(Icons.edit, size: 16, color: Color(0xFFFF7B39)),
                  onPressed: () => _editOrderDetails(order, time, index),
                  padding: EdgeInsets.zero,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  icon: Icon(Icons.delete, size: 16, color: Colors.red),
                  onPressed: () => _showDeleteConfirmation(order, time, index),
                  padding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInfoChip(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Text(
        text,
        style: GoogleFonts.poppins(
          fontSize: 12,
          color: Colors.grey[700],
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  String _generateOrderTitle(WeeklyOrder order) {
    if (order.items.length <= 1) {
      return order.itemTitle;
    }

    if (order.itemTitle.contains('+') && order.itemTitle.contains('more')) {
      return order.itemTitle;
    }

    String firstItem = order.items.isNotEmpty ? order.items.first : 'Items';
    return "$firstItem +${order.items.length - 1} more";
  }

  void _showDeleteConfirmation(WeeklyOrder order, String time, int index) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            "Delete Order",
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
          ),
          content: Text(
            "Are you sure you want to delete this order?",
            style: GoogleFonts.poppins(),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                "Cancel",
                style: GoogleFonts.poppins(color: Colors.grey[600]),
              ),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                _deleteOrderFromFirestore(order, time, index);
              },
              child: Text(
                "Delete",
                style: GoogleFonts.poppins(color: Colors.red),
              ),
            ),
          ],
        );
      },
    );
  }

  void _deleteOrderFromFirestore(
    WeeklyOrder order,
    String time,
    int index,
  ) async {
    try {
      final batch = FirebaseFirestore.instance.batch();

      // Delete from user's weekly_orders collection
      final userOrderRef = FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userId)
          .collection('weekly_orders')
          .doc(order.id);
      batch.delete(userOrderRef);

      await batch.commit();

      final weeklyOrderModel = Provider.of<WeeklyOrderModel>(
        context,
        listen: false,
      );
      weeklyOrderModel.removeOrderFromLocalList(order.id);

      setState(() {
        _editedOrders[time]!.removeAt(index);
        if (_editedOrders[time]!.isEmpty) {
          _editedOrders.remove(time);
        }
        _hasChanges = true;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Order deleted successfully!'),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 2),
        ),
      );
    } catch (e) {
      logger.e('Error deleting order: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error deleting order: $e'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  void _editOrderDetails(WeeklyOrder order, String time, int index) {
    TextEditingController quantityController = TextEditingController(
      text: order.quantity.toString(),
    );
    TextEditingController locationController = TextEditingController(
      text: order.location,
    );

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(
            'Edit Order',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: quantityController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Quantity',
                  border: OutlineInputBorder(),
                  labelStyle: GoogleFonts.poppins(),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: locationController,
                decoration: InputDecoration(
                  labelText: 'Delivery Location',
                  border: OutlineInputBorder(),
                  labelStyle: GoogleFonts.poppins(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Cancel',
                style: GoogleFonts.poppins(color: Colors.grey[600]),
              ),
            ),
            TextButton(
              onPressed: () {
                final newQuantity =
                    int.tryParse(quantityController.text) ?? order.quantity;
                final newLocation = locationController.text;

                if (newQuantity != order.quantity ||
                    newLocation != order.location) {
                  _updateOrderInFirestore(
                    order,
                    time,
                    index,
                    newQuantity,
                    newLocation,
                  );
                }
                Navigator.of(context).pop();
              },
              child: Text(
                'Save',
                style: GoogleFonts.poppins(color: Color(0xFFFF7B39)),
              ),
            ),
          ],
        );
      },
    );
  }

  void _updateOrderInFirestore(
    WeeklyOrder order,
    String time,
    int index,
    int newQuantity,
    String newLocation,
  ) async {
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userId)
          .collection('weekly_orders')
          .doc(order.id)
          .update({'quantity': newQuantity, 'location': newLocation});

      final weeklyOrderModel = Provider.of<WeeklyOrderModel>(
        context,
        listen: false,
      );

      final updatedOrder = WeeklyOrder(
        id: order.id,
        itemTitle: order.itemTitle,
        price: order.price,
        quantity: newQuantity,
        location: newLocation,
        time: order.time,
        date: order.date,
        isScheduled: order.isScheduled,
        createdAt: order.createdAt,
        category: order.category,
        day: order.day,
        items: order.items,
      );

      weeklyOrderModel.updateOrderInLocalList(updatedOrder);

      setState(() {
        _editedOrders[time]![index] = updatedOrder;
        _hasChanges = true;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Order updated successfully!'),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 2),
        ),
      );
    } catch (e) {
      logger.e('Error updating order: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error updating order: $e'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  void _saveChanges() {
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    super.dispose();
  }
}
