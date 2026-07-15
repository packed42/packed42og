import 'package:flutter/material.dart';

import 'package:google_fonts/google_fonts.dart';
// Import the scaling utilityimport 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:packed42/domain/models/weekly_order_model.dart';
import 'edit_schedule.dart';

class WeeklySchedule extends StatelessWidget {
  final String userId; // Add userId parameter

  const WeeklySchedule({super.key, required this.userId}); // Update constructor

  @override
  Widget build(BuildContext context) {
    final weeklyOrders = Provider.of<WeeklyOrderModel>(context);
    final groupedOrders = weeklyOrders.groupedOrderDays;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'Weekly Schedule',
          style: GoogleFonts.poppins(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: Colors.black,
          ),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: groupedOrders.isEmpty
              ? Center(
                  child: Text(
                    'No scheduled orders for this week',
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      color: Colors.grey[700],
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: groupedOrders.length,
                  itemBuilder: (context, index) {
                    final group = groupedOrders[index];
                    final date = group['date'] as String?;
                    final ordersByTime =
                        group['ordersByTime']
                            as Map<String, List<WeeklyOrder>>?;
                    if (date == null ||
                        ordersByTime == null ||
                        ordersByTime.isEmpty) {
                      return const SizedBox.shrink();
                    }
                    return Consumer<WeeklyOrderModel>(
                      builder: (context, weeklyOrders, child) {
                        return Card(
                          elevation: 2,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: ListTile(
                            title: Text(
                              date,
                              style: GoogleFonts.poppins(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              '${ordersByTime.entries.length} time slot(s)',
                              style: GoogleFonts.poppins(
                                fontSize: 14,
                                color: Colors.grey[700],
                              ),
                            ),
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => EditSchedule(
                                    date: date,
                                    ordersByTime: ordersByTime,
                                    userId: userId, // Add userId here
                                  ),
                                ),
                              );
                            },
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
      ),
    );
  }
}
