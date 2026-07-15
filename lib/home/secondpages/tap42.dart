import 'package:flutter/material.dart';

import 'package:google_fonts/google_fonts.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';

class Tap42Page extends StatefulWidget {
  final String userId;
  final String username;

  const Tap42Page({super.key, required this.userId, required this.username});

  @override
  State<Tap42Page> createState() => _Tap42PageState();
}

class _Tap42PageState extends State<Tap42Page> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  int _remainingDeliveries =
      2; // Premium members get 2 instant deliveries per week
  bool _isLoading = true;
  List<Map<String, dynamic>> _deliveryHistory = [];

  @override
  void initState() {
    super.initState();
    _loadDeliveryData();
  }

  Future<void> _loadDeliveryData() async {
    try {
      // Get current week's deliveries
      final now = DateTime.now();
      final startOfWeek = now.subtract(Duration(days: now.weekday - 1));
      final startOfWeekStr = DateFormat('yyyy-MM-dd').format(startOfWeek);

      final deliverySnapshot = await _firestore
          .collection('urgent_orders')
          .where('userId', isEqualTo: widget.userId)
          .where('date', isGreaterThanOrEqualTo: startOfWeekStr)
          .get();

      final usedThisWeek = deliverySnapshot.docs.length;
      setState(() {
        _remainingDeliveries = (2 - usedThisWeek).clamp(0, 2);
        _deliveryHistory = deliverySnapshot.docs
            .map((doc) => doc.data())
            .toList();
        _isLoading = false;
      });
    } catch (e) {
      print('Error loading delivery data: $e');
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _requestInstantDelivery() async {
    if (_remainingDeliveries <= 0) {
      _showErrorDialog(
        'Weekly Limit Reached',
        'You have used all your instant deliveries for this week. Your limit resets every Monday.',
      );
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      // Create urgent order
      final now = DateTime.now();
      final orderId = _firestore.collection('urgent_orders').doc().id;

      final urgentOrder = {
        'orderId': orderId,
        'userId': widget.userId,
        'username': widget.username,
        'type': 'instant_delivery',
        'status': 'pending',
        'date': DateFormat('yyyy-MM-dd').format(now),
        'timestamp': FieldValue.serverTimestamp(),
        'requestedAt': now.toIso8601String(),
        'estimatedDelivery': DateFormat(
          'HH:mm',
        ).format(now.add(const Duration(minutes: 42))),
        'priority': 'high',
        'remainingDeliveries': _remainingDeliveries - 1,
      };

      await _firestore
          .collection('urgent_orders')
          .doc(orderId)
          .set(urgentOrder);

      // Update user's delivery count for the week
      await _firestore
          .collection('user_delivery_stats')
          .doc(widget.userId)
          .set({
            'lastDeliveryDate': DateFormat('yyyy-MM-dd').format(now),
            'deliveriesThisWeek': FieldValue.increment(1),
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));

      setState(() {
        _remainingDeliveries--;
        _deliveryHistory.insert(0, urgentOrder);
      });

      _showSuccessDialog();
    } catch (e) {
      _showErrorDialog(
        'Delivery Failed',
        'Could not process your request. Please try again.',
      );
    }
  }

  void _showSuccessDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delivery Requested!', style: GoogleFonts.poppins()),
        content: Text(
          'Your instant delivery has been requested. '
          'Estimated delivery time: 42 minutes.\n\n'
          'Remaining instant deliveries this week: $_remainingDeliveries',
          style: GoogleFonts.poppins(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('OK', style: GoogleFonts.poppins()),
          ),
        ],
      ),
    );
  }

  void _showErrorDialog(String title, String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title, style: GoogleFonts.poppins()),
        content: Text(message, style: GoogleFonts.poppins()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('OK', style: GoogleFonts.poppins()),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A1A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'Tap 42 - Instant Delivery',
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Colors.orange))
          : Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Main Tap 42 Card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF2D2D2D), Color(0xFF1A1A1A)],
                      ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.3),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        Text(
                          'TAP 42',
                          style: GoogleFonts.poppins(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: Colors.orange,
                            letterSpacing: 2,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Instant Delivery Service',
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            color: Colors.white70,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.3),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _buildInfoItem(
                                Icons.timer,
                                '42 min',
                                'Delivery Time',
                              ),
                              _buildInfoItem(
                                Icons.local_shipping,
                                'Instant',
                                'Priority',
                              ),
                              _buildInfoItem(
                                Icons.star,
                                'Premium',
                                'Exclusive',
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'Remaining this week:',
                          style: GoogleFonts.poppins(
                            color: Colors.white70,
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          '$_remainingDeliveries / 2',
                          style: GoogleFonts.poppins(
                            color: Colors.orange,
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 20),
                        ElevatedButton(
                          onPressed: _remainingDeliveries > 0
                              ? _requestInstantDelivery
                              : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.orange,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 40,
                              vertical: 16,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(25),
                            ),
                          ),
                          child: Text(
                            _remainingDeliveries > 0
                                ? 'REQUEST INSTANT DELIVERY'
                                : 'WEEKLY LIMIT REACHED',
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Delivery History
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Recent Deliveries',
                          style: GoogleFonts.poppins(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Expanded(
                          child: _deliveryHistory.isEmpty
                              ? Center(
                                  child: Text(
                                    'No recent instant deliveries',
                                    style: GoogleFonts.poppins(
                                      color: Colors.white54,
                                    ),
                                  ),
                                )
                              : ListView.builder(
                                  itemCount: _deliveryHistory.length,
                                  itemBuilder: (context, index) {
                                    final delivery = _deliveryHistory[index];
                                    return _buildDeliveryItem(delivery);
                                  },
                                ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildInfoItem(IconData icon, String value, String label) {
    return Column(
      children: [
        Icon(icon, color: Colors.orange, size: 24),
        const SizedBox(height: 4),
        Text(
          value,
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          label,
          style: GoogleFonts.poppins(color: Colors.white54, fontSize: 12),
        ),
      ],
    );
  }

  Widget _buildDeliveryItem(Map<String, dynamic> delivery) {
    final date = delivery['requestedAt'] != null
        ? DateFormat(
            'MMM dd, HH:mm',
          ).format(DateTime.parse(delivery['requestedAt']))
        : 'Unknown date';

    final status = delivery['status'] ?? 'pending';
    final estimated = delivery['estimatedDelivery'] ?? 'Unknown';

    Color statusColor = Colors.orange;
    if (status == 'delivered') statusColor = Colors.green;
    if (status == 'cancelled') statusColor = Colors.red;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.3),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.local_shipping, color: statusColor),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Instant Delivery',
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Estimated: $estimated • $date',
                  style: GoogleFonts.poppins(
                    color: Colors.white54,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: statusColor.withOpacity(0.2),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              status.toUpperCase(),
              style: GoogleFonts.poppins(
                color: statusColor,
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
