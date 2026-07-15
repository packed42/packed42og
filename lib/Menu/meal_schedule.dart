import 'package:flutter/material.dart';

import 'package:google_fonts/google_fonts.dart';
// Import the scaling utilityimport 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:intl/intl.dart';
import 'package:packed42/domain/models/weekly_order_model.dart';
import 'edit_schedule.dart';

class MealSchedulePage extends StatefulWidget {
  final String userId; // Add userId parameter

  const MealSchedulePage({
    super.key,
    required this.userId,
  }); // Update constructor

  @override
  State<MealSchedulePage> createState() => _MealSchedulePageState();
}

class _MealSchedulePageState extends State<MealSchedulePage> {
  CalendarFormat _calendarFormat = CalendarFormat.week;
  DateTime _focusedDay = tz.TZDateTime.now(tz.getLocation('Asia/Brunei'));
  DateTime? _selectedDay;

  @override
  void initState() {
    super.initState();
    _selectedDay = _focusedDay;
  }

  @override
  Widget build(BuildContext context) {
    final weeklyOrders = Provider.of<WeeklyOrderModel>(context);
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'Meal Schedule',
          style: GoogleFonts.poppins(
            fontSize: 24,
            fontWeight: FontWeight.w600,
            color: Colors.black,
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            TableCalendar(
              firstDay: tz.TZDateTime(
                tz.getLocation('Asia/Brunei'),
                2023,
                1,
                1,
              ),
              lastDay: tz.TZDateTime(
                tz.getLocation('Asia/Brunei'),
                2026,
                12,
                31,
              ),
              focusedDay: _focusedDay,
              calendarFormat: _calendarFormat,
              selectedDayPredicate: (day) {
                return isSameDay(_selectedDay, day);
              },
              onDaySelected: (selectedDay, focusedDay) {
                if (!isSameDay(_selectedDay, selectedDay)) {
                  setState(() {
                    _selectedDay = selectedDay;
                    _focusedDay = focusedDay;
                  });
                }
              },
              onFormatChanged: (format) {
                if (_calendarFormat != format) {
                  setState(() {
                    _calendarFormat = format;
                  });
                }
              },
              onPageChanged: (focusedDay) {
                _focusedDay = focusedDay;
              },
              calendarStyle: CalendarStyle(
                todayDecoration: BoxDecoration(
                  color: const Color.fromARGB(
                    255,
                    255,
                    123,
                    57,
                  ).withOpacity(0.5),
                  shape: BoxShape.circle,
                ),
                selectedDecoration: const BoxDecoration(
                  color: Color.fromARGB(255, 255, 123, 57),
                  shape: BoxShape.circle,
                ),
                markerDecoration: const BoxDecoration(
                  color: Colors.red,
                  shape: BoxShape.circle,
                ),
              ),
              daysOfWeekStyle: DaysOfWeekStyle(
                weekdayStyle: GoogleFonts.poppins(fontSize: 14),
                weekendStyle: GoogleFonts.poppins(
                  fontSize: 14,
                  color: Colors.red,
                ),
              ),
              headerStyle: HeaderStyle(
                formatButtonTextStyle: GoogleFonts.poppins(fontSize: 14),
                titleTextStyle: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
                formatButtonDecoration: BoxDecoration(
                  border: Border.all(color: Colors.grey),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              eventLoader: (day) {
                return weeklyOrders.getOrdersForDate(day, isScheduled: true);
              },
            ),
            const SizedBox(height: 16),
            Expanded(
              child: Consumer<WeeklyOrderModel>(
                builder: (context, weeklyOrders, child) {
                  final orders = weeklyOrders.getOrdersForDate(
                    _selectedDay!,
                    isScheduled: true,
                  );
                  if (orders.isEmpty) {
                    return Center(
                      child: Text(
                        'No meals scheduled for this day',
                        style: GoogleFonts.poppins(
                          fontSize: 16,
                          color: Colors.grey[700],
                        ),
                      ),
                    );
                  }
                  final ordersByTime = <String, List<WeeklyOrder>>{};
                  for (var order in orders) {
                    ordersByTime.putIfAbsent(order.time, () => []).add(order);
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    itemCount: ordersByTime.length,
                    itemBuilder: (context, index) {
                      final time = ordersByTime.keys.toList()[index];
                      final timeOrders = ordersByTime[time]!;
                      return Consumer<WeeklyOrderModel>(
                        builder: (context, weeklyOrders, child) {
                          return Card(
                            elevation: 2,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: ListTile(
                              title: Text(
                                time,
                                style: GoogleFonts.poppins(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                '${timeOrders.length} item(s)',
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
                                      date: DateFormat(
                                        'EEE, MMM d',
                                      ).format(_selectedDay!),
                                      ordersByTime: ordersByTime.isEmpty
                                          ? {}
                                          : ordersByTime,
                                      userId: widget.userId, // Add userId here
                                    ),
                                  ),
                                );
                              },
                            ),
                          );
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
