import 'package:flutter/material.dart';

import 'package:google_fonts/google_fonts.dart';
import '../scaling_utils.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'package:packed42/presentation/providers/refresh_service.dart';
import 'dart:async';
import 'package:packed42/services/user_service.dart';
import '../services/membership_service.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:intl/intl.dart';

class MembershipPage extends StatefulWidget {
  const MembershipPage({super.key});

  @override
  State<MembershipPage> createState() => _MembershipPageState();
}

class _MembershipPageState extends State<MembershipPage> {
  String _username = '';
  String _realName = '';
  int _ordersThisMonth = 0;
  final int _orderTarget = 20;
  bool _isLoading = true;
  bool _isGuest = false;
  bool _hasPremium = false;
  StreamSubscription<QuerySnapshot>? _ordersSubscription;
  late RefreshService _refreshService;

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  Future<void> _refreshMembershipStatus() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      final HttpsCallable callable = FirebaseFunctions.instance.httpsCallable(
        'forceMembershipUpdate',
      );
      final results = await callable();

      setState(() {
        _ordersThisMonth = results.data['ordersThisMonth'];
        _hasPremium = results.data['tier'] == 'premium';
      });

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(results.data['message'])));
    } catch (e) {
      if (e.toString().contains('AppCheckProvider')) {
        print(
          'App Check not configured; check Firebase Console and app initialization.',
        );
      }
      print('Error refreshing membership: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to refresh membership status')),
      );
    }
  }

  Future<void> _loadUserData() async {
    final user = FirebaseAuth.instance.currentUser;
    print('User UID: ${user?.uid}');
    print('Is Guest: ${user?.isAnonymous ?? true}');
    _isGuest = user?.isAnonymous ?? false;

    if (user == null || _isGuest) {
      print('User is guest or null, showing guest message');

      setState(() {
        _isLoading = false;
        _hasPremium = false; // Explicitly set for guests
      });
      return;
    }
    print('Loading user data for: ${user.uid}');

    try {
      final userData = await UserService.getUserData(user.uid);
      if (userData != null) {
        setState(() {
          _username = userData['username'] ?? '';
          _realName = userData['realName'] ?? _username;
          _hasPremium = userData['hasPremium'] ?? false;
        });
      }

      final membershipData = await MembershipService.getMembershipStatus(
        user.uid,
      );
      if (membershipData != null) {
        setState(() {
          _ordersThisMonth = membershipData['ordersThisMonth'] ?? 0;
          if (!_hasPremium) {
            _hasPremium =
                membershipData['tier'] == MembershipService.premiumTier;
          }
        });
      }

      _setupOrdersStream();
    } catch (e) {
      print('Error loading user data: $e');
      setState(() {
        _isLoading = false;
        _hasPremium = false; // Default to false on error
      });
    }
  }

  void _setupOrdersStream() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final firstDayOfMonth = DateTime(
      DateTime.now().year,
      DateTime.now().month,
      1,
    );

    _ordersSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('orders')
        .where(
          'date',
          isGreaterThanOrEqualTo: firstDayOfMonth.toIso8601String(),
        )
        .where(
          'status',
          whereIn: ['confirmed', 'preparing', 'out_for_delivery', 'delivered'],
        ) // Only count confirmed and beyond
        .snapshots()
        .listen(
          (snapshot) {
            if (mounted) {
              setState(() {
                _ordersThisMonth = snapshot.docs.length;
                _hasPremium = _ordersThisMonth >= _orderTarget;
                _isLoading = false;
              });
            }
          },
          onError: (error) {
            if (mounted) {
              setState(() {
                _isLoading = false;
              });
            }
          },
        );
  }

  Future<void> _loadOrderData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final firstDayOfMonth = DateTime(
        DateTime.now().year,
        DateTime.now().month,
        1,
      );

      try {
        final snapshot = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('orders')
            .where(
              'date',
              isGreaterThanOrEqualTo: firstDayOfMonth.toIso8601String(),
            )
            .where(
              'status',
              whereIn: [
                'confirmed',
                'preparing',
                'out_for_delivery',
                'delivered',
              ],
            ) // Only count confirmed and beyond
            .get();

        if (mounted) {
          setState(() {
            _ordersThisMonth = snapshot.docs.length;
            if (!_hasPremium) {
              _hasPremium = _ordersThisMonth >= _orderTarget;
            }
          });
        }
      } catch (error) {
        print('Error loading orders: $error');
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _refreshService = Provider.of<RefreshService>(context, listen: false);

    if (!_isGuest) {
      _refreshService.addListener(_loadOrderData);
    }
  }

  @override
  void dispose() {
    if (!_isGuest) {
      _refreshService.removeListener(_loadOrderData);
    }
    _ordersSubscription?.cancel();
    super.dispose();
  }

  // Helper method to get recent orders stream
  Stream<QuerySnapshot> _getRecentOrdersStream() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return const Stream<QuerySnapshot>.empty();
    }

    return FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('orders')
        .where(
          'status',
          whereIn: ['confirmed', 'preparing', 'out_for_delivery', 'delivered'],
        )
        .orderBy('createdAt', descending: true)
        .limit(20)
        .snapshots();
  }

  @override
  Widget build(BuildContext context) {
    final progress = _ordersThisMonth / _orderTarget;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF5F5F5),
        surfaceTintColor: Colors.transparent,
        title: Text(
          'Membership',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            fontSize: ScalingUtils.getResponsiveFontSize(18),
          ),
        ),
        actions: [
          if (!_isGuest)
            IconButton(
              icon: Icon(
                Icons.refresh,
                size: ScalingUtils.getResponsiveDimension(24),
              ),
              onPressed: _refreshMembershipStatus,
              tooltip: 'Refresh membership status',
            ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(20)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_isGuest) _buildGuestMessage(),
                  if (!_isGuest) ...[
                    _buildMembershipCard(),
                    SizedBox(height: ScalingUtils.getResponsiveDimension(24)),
                    _buildBenefitsSection(),
                    SizedBox(height: ScalingUtils.getResponsiveDimension(24)),
                    _buildProgressSection(progress),
                    if (!_hasPremium) _buildUpgradePrompt(),
                    SizedBox(height: ScalingUtils.getResponsiveDimension(24)),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildMembershipCard() {
    return Container(
      width: double.infinity,
      height: ScalingUtils.getResponsiveDimension(200),
      decoration: BoxDecoration(
        gradient: _hasPremium
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF2D2D2D),
                  Color(0xFF1A1A1A),
                  Color(0xFF2D2D2D),
                ],
              )
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  const Color.fromARGB(255, 255, 255, 255),
                  const Color.fromARGB(255, 226, 226, 226),
                  const Color.fromARGB(255, 255, 255, 255),
                ],
              ),
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(16),
        ),
        boxShadow: _hasPremium
            ? [
                BoxShadow(
                  color: Colors.black.withOpacity(0.3),
                  blurRadius: ScalingUtils.getResponsiveDimension(10),
                  spreadRadius: ScalingUtils.getResponsiveDimension(2),
                  offset: const Offset(0, 4),
                ),
              ]
            : [
                BoxShadow(
                  color: const Color.fromARGB(255, 49, 49, 49).withOpacity(0.2),
                  blurRadius: ScalingUtils.getResponsiveDimension(5),
                  spreadRadius: ScalingUtils.getResponsiveDimension(1),
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Stack(
        children: [
          Positioned(
            top: ScalingUtils.getResponsiveDimension(-20),
            right: ScalingUtils.getResponsiveDimension(-20),
            child: Icon(
              Icons.circle,
              size: ScalingUtils.getResponsiveDimension(80),
              color: Colors.white.withOpacity(_hasPremium ? 0.05 : 0.03),
            ),
          ),
          Positioned(
            bottom: ScalingUtils.getResponsiveDimension(-30),
            left: ScalingUtils.getResponsiveDimension(-30),
            child: Icon(
              Icons.circle,
              size: ScalingUtils.getResponsiveDimension(100),
              color: Colors.white.withOpacity(_hasPremium ? 0.05 : 0.03),
            ),
          ),

          Padding(
            padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(20)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'PACKED',
                      style: GoogleFonts.poppins(
                        fontSize: ScalingUtils.getResponsiveFontSize(12),
                        color: _hasPremium
                            ? Colors.white
                            : const Color.fromARGB(255, 212, 212, 212),
                        fontWeight: FontWeight.w700,
                        letterSpacing: 2,
                      ),
                    ),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: ScalingUtils.getResponsiveDimension(8),
                        vertical: ScalingUtils.getResponsiveDimension(4),
                      ),
                      decoration: BoxDecoration(
                        color: _hasPremium
                            ? Colors.grey[800]!
                            : const Color.fromARGB(255, 255, 255, 255),
                        borderRadius: BorderRadius.circular(
                          ScalingUtils.getResponsiveDimension(12),
                        ),
                        border: Border.all(
                          color: Colors.white.withOpacity(
                            _hasPremium ? 0.2 : 0.1,
                          ),
                        ),
                      ),
                      child: Text(
                        _hasPremium ? 'PREMIUM' : 'STANDARD',
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(8),
                          color: _hasPremium
                              ? Colors.white
                              : const Color.fromARGB(255, 167, 167, 167),
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                  ],
                ),

                Expanded(
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '42',
                          style: GoogleFonts.montserrat(
                            fontSize: ScalingUtils.getResponsiveFontSize(30),
                            color: _hasPremium
                                ? Colors.white
                                : Colors.grey[400],
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1,
                          ),
                        ),
                        SizedBox(
                          height: ScalingUtils.getResponsiveDimension(8),
                        ),
                        Text(
                          _hasPremium ? 'PACKED PREMIUM' : 'STANDARD',
                          style: GoogleFonts.poppins(
                            fontSize: ScalingUtils.getResponsiveFontSize(14),
                            color: _hasPremium
                                ? Colors.white
                                : Colors.grey[400],
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1,
                          ),
                        ),
                        if (!_hasPremium)
                          Padding(
                            padding: EdgeInsets.only(
                              top: ScalingUtils.getResponsiveDimension(4),
                            ),
                            child: Text(
                              'Complete $_orderTarget orders to unlock',
                              style: GoogleFonts.poppins(
                                fontSize: ScalingUtils.getResponsiveFontSize(
                                  11,
                                ),
                                color: Colors.grey[400],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'MEM #${_realName.isNotEmpty ? _realName.substring(0, 3).toUpperCase() : _username.substring(0, 3).toUpperCase()}',
                      style: GoogleFonts.poppins(
                        fontSize: ScalingUtils.getResponsiveFontSize(10),
                        color: _hasPremium
                            ? Colors.white
                            : const Color.fromARGB(255, 91, 91, 91),
                        letterSpacing: 1,
                      ),
                    ),
                    Text(
                      _hasPremium ? 'SINCE 01/24' : 'IN PROGRESS',
                      style: GoogleFonts.poppins(
                        fontSize: ScalingUtils.getResponsiveFontSize(9),
                        color: _hasPremium
                            ? Colors.white
                            : const Color.fromARGB(255, 91, 91, 91),
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          if (_hasPremium)
            Positioned(
              top: 0,
              right: 0,
              child: Container(
                width: ScalingUtils.getResponsiveDimension(60),
                height: ScalingUtils.getResponsiveDimension(60),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [Colors.white.withOpacity(0.1), Colors.transparent],
                  ),
                  borderRadius: BorderRadius.only(
                    topRight: Radius.circular(
                      ScalingUtils.getResponsiveDimension(16),
                    ),
                    bottomLeft: Radius.circular(
                      ScalingUtils.getResponsiveDimension(50),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildUpgradePrompt() {
    return Container(
      margin: EdgeInsets.only(top: ScalingUtils.getResponsiveDimension(16)),
      padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16)),
      decoration: BoxDecoration(
        color: const Color.fromARGB(255, 48, 48, 48),
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(12),
        ),
        border: Border.all(color: const Color.fromARGB(255, 0, 0, 0)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.info_outline,
            color: const Color.fromARGB(255, 255, 255, 255),
            size: ScalingUtils.getResponsiveDimension(20),
          ),
          SizedBox(width: ScalingUtils.getResponsiveDimension(12)),
          Expanded(
            child: Text(
              'Complete ${_orderTarget - _ordersThisMonth} orders until eligible for membership.',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(12),
                color: const Color.fromARGB(255, 255, 255, 255),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBenefitsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Member Benefits',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(18),
            fontWeight: FontWeight.w600,
          ),
        ),
        SizedBox(height: ScalingUtils.getResponsiveDimension(5)),
        Container(
          decoration: BoxDecoration(
            color: const Color.fromARGB(255, 28, 28, 28),
            borderRadius: BorderRadius.circular(
              ScalingUtils.getResponsiveDimension(14),
            ),
            border: Border.all(color: const Color.fromARGB(255, 255, 255, 255)),
          ),
          width: double.infinity,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: ScalingUtils.getResponsiveDimension(12),
              vertical: ScalingUtils.getResponsiveDimension(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildBenefitItem('Members-only menu items'),
                Text(
                  '- Special dishes, seasonal meals',
                  style: GoogleFonts.poppins(
                    color: const Color.fromARGB(255, 191, 191, 191),
                    fontSize: ScalingUtils.getResponsiveFontSize(12),
                  ),
                ),
                SizedBox(height: ScalingUtils.getResponsiveDimension(14)),
                _buildBenefitItem('Customisable meals'),
                Text(
                  '- Create fully customized orders',
                  style: GoogleFonts.poppins(
                    color: const Color.fromARGB(255, 191, 191, 191),
                    fontSize: ScalingUtils.getResponsiveFontSize(12),
                  ),
                ),
                SizedBox(height: ScalingUtils.getResponsiveDimension(14)),
                _buildBenefitItem('"Tap 42"'),
                Text(
                  '- One-tap urgent delivery with priority dispatch',
                  style: GoogleFonts.poppins(
                    color: const Color.fromARGB(255, 191, 191, 191),
                    fontSize: ScalingUtils.getResponsiveFontSize(12),
                  ),
                ),
                SizedBox(height: ScalingUtils.getResponsiveDimension(14)),
                _buildBenefitItem('Priority deliveries'),
                Text(
                  '- Members\' orders always get dispatched first',
                  style: GoogleFonts.poppins(
                    color: const Color.fromARGB(255, 191, 191, 191),
                    fontSize: ScalingUtils.getResponsiveFontSize(12),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBenefitItem(String text) {
    return Padding(
      padding: EdgeInsets.symmetric(
        vertical: ScalingUtils.getResponsiveDimension(4),
      ),
      child: Row(
        children: [
          Icon(
            Icons.check_circle,
            color: const Color.fromARGB(255, 255, 255, 255),
            size: ScalingUtils.getResponsiveDimension(14),
          ),
          SizedBox(width: ScalingUtils.getResponsiveDimension(12)),
          Text(
            text,
            style: GoogleFonts.poppins(
              color: Colors.white,
              fontSize: ScalingUtils.getResponsiveFontSize(14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressSection(double progress) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Monthly Progress',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(18),
            fontWeight: FontWeight.w600,
            color: const Color.fromARGB(212, 0, 0, 0),
          ),
        ),
        SizedBox(height: ScalingUtils.getResponsiveDimension(12)),
        _isLoading
            ? CircularProgressIndicator()
            : LinearProgressIndicator(
                value: progress,
                backgroundColor: Colors.grey[300],
                color: const Color.fromARGB(255, 0, 0, 0),
                minHeight: ScalingUtils.getResponsiveDimension(15),
                borderRadius: BorderRadius.circular(
                  ScalingUtils.getResponsiveDimension(12),
                ),
              ),
        SizedBox(height: ScalingUtils.getResponsiveDimension(8)),
        Text(
          _isLoading
              ? 'Loading...'
              : '$_ordersThisMonth/$_orderTarget orders this month',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(14),
          ),
        ),
        SizedBox(height: ScalingUtils.getResponsiveDimension(4)),

        if (!_isGuest && !_isLoading) ...[
          SizedBox(height: ScalingUtils.getResponsiveDimension(16)),
          Text(
            'Recent Orders',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(16),
              fontWeight: FontWeight.w600,
              color: const Color.fromARGB(212, 0, 0, 0),
            ),
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(8)),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(
                ScalingUtils.getResponsiveDimension(12),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.grey.withOpacity(0.1),
                  blurRadius: ScalingUtils.getResponsiveDimension(4),
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            constraints: BoxConstraints(
              maxHeight: ScalingUtils.getResponsiveDimension(400),
            ),
            child: _OrderHistoryList(ordersStream: _getRecentOrdersStream()),
          ),
        ],
      ],
    );
  }

  Widget _buildGuestMessage() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Membership Benefits',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(18),
            fontWeight: FontWeight.w600,
          ),
        ),
        SizedBox(height: ScalingUtils.getResponsiveDimension(12)),
        Card(
          child: Padding(
            padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Create an account to unlock membership benefits!',
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w500,
                    fontSize: ScalingUtils.getResponsiveFontSize(16),
                  ),
                ),
                SizedBox(height: ScalingUtils.getResponsiveDimension(8)),
                Text(
                  'As a member, you\'ll enjoy exclusive benefits like discounts, priority ordering, and special offers.',
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(14),
                    color: Colors.grey,
                  ),
                ),
                SizedBox(height: ScalingUtils.getResponsiveDimension(16)),
                ElevatedButton(
                  onPressed: () => Navigator.pushNamed(context, '/signup'),
                  child: Text(
                    'Create Account',
                    style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(14),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// Move the nested classes inside the state class
class _OrderHistoryList extends StatefulWidget {
  final Stream<QuerySnapshot> ordersStream;
  const _OrderHistoryList({required this.ordersStream});
  @override
  __OrderHistoryListState createState() => __OrderHistoryListState();
}

class __OrderHistoryListState extends State<_OrderHistoryList> {
  final Map<String, bool> _expandedOrders = {};

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: widget.ordersStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(16.0),
            child: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError) {
          return Padding(
            padding: const EdgeInsets.all(16.0),
            child: Text(
              'Error loading orders',
              style: GoogleFonts.poppins(color: Colors.red),
            ),
          );
        }

        final orders = snapshot.data?.docs ?? [];
        if (orders.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(16.0),
            child: Text(
              'No orders found',
              style: GoogleFonts.poppins(color: Colors.grey),
            ),
          );
        }

        return Scrollbar(
          child: ListView.builder(
            shrinkWrap: true,
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: orders.length,
            itemBuilder: (context, index) {
              final orderDoc = orders[index];
              final orderData = orderDoc.data() as Map<String, dynamic>;

              return _OrderItem(
                orderData: orderData,
                orderId: orderDoc.id,
                isExpanded: _expandedOrders[orderDoc.id] ?? false,
                onTap: () => setState(
                  () => _expandedOrders[orderDoc.id] =
                      !(_expandedOrders[orderDoc.id] ?? false),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _OrderItem extends StatelessWidget {
  final Map<String, dynamic> orderData;
  final String orderId;
  final bool isExpanded;
  final VoidCallback onTap;

  const _OrderItem({
    required this.orderData,
    required this.orderId,
    required this.isExpanded,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final orderDate = orderData['date'] != null
        ? DateTime.tryParse(orderData['date'])
        : null;
    final items = orderData['items'] is List
        ? (orderData['items'] as List)
        : [];
    final total = orderData['totalPrice']?.toStringAsFixed(2) ?? '0.00';
    final status = orderData['status']?.toString() ?? 'Completed';
    final isScheduled = orderData['isScheduled'] ?? false;
    final mealType = orderData['mealType']?.toString() ?? '';
    final location = orderData['location']?.toString() ?? '';

    return Column(
      children: [
        ListTile(
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isScheduled
                  ? const Color.fromARGB(255, 0, 0, 0)
                  : const Color.fromARGB(255, 59, 59, 59),

              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              isScheduled ? Icons.calendar_today : Icons.flash_on,
              color: Colors.white,
              size: 20,
            ),
          ),
          title: Text(
            'Order #${orderId.substring(0, 8)}',
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w500,
              fontSize: 14,
            ),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                orderDate != null
                    ? DateFormat('MMM dd, yyyy - HH:mm').format(orderDate)
                    : 'Date not available',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  color: Colors.grey[600],
                ),
              ),
              if (mealType.isNotEmpty)
                Text(
                  '$mealType • ${isScheduled ? 'Scheduled' : 'Quick'}',
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: Colors.grey[500],
                  ),
                ),
            ],
          ),
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'BND $total',
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              Text(
                '${items.length} item${items.length != 1 ? 's' : ''}',
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  color: Colors.grey[600],
                ),
              ),
            ],
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 8,
          ),
          minLeadingWidth: 0,
          onTap: onTap,
        ),

        if (isExpanded)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            margin: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: const Color.fromARGB(255, 248, 248, 248),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.grey.withOpacity(0.2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.circle, size: 8, color: _getStatusColor(status)),
                    const SizedBox(width: 8),
                    Text(
                      'Status: $status',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                if (location.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Location: $location',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: Colors.grey[600],
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                if (items.isNotEmpty) ...[
                  Text(
                    'Items Ordered:',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ...items.asMap().entries.map((entry) {
                    final item = entry.value;
                    final itemTitle = item is Map
                        ? item['title']?.toString() ?? 'Unknown Item'
                        : item.toString();
                    final quantity = item is Map
                        ? item['quantity']?.toString() ?? '1'
                        : '1';
                    final price = item is Map
                        ? (item['price'] ?? 0.0) is num
                              ? (item['price'] as num).toDouble()
                              : 0.0
                        : 0.0;

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Container(
                            width: 4,
                            height: 4,
                            decoration: BoxDecoration(
                              color: Colors.grey[600],
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              itemTitle,
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                color: Colors.grey[700],
                              ),
                            ),
                          ),
                          Text(
                            'x$quantity',
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: Colors.grey[600],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'BND ${price.toStringAsFixed(2)}',
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: Colors.grey[600],
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                ],
                if (orderData['totalCalories'] != null) ...[
                  const Divider(height: 1),
                  const SizedBox(height: 8),
                  Text(
                    'Nutrition Summary:',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildNutritionBadge(
                        'Calories',
                        '${orderData['totalCalories']?.round() ?? 0} kcal',
                      ),
                      _buildNutritionBadge(
                        'Protein',
                        '${orderData['totalProtein']?.toStringAsFixed(1) ?? '0'}g',
                      ),
                      _buildNutritionBadge(
                        'Carbs',
                        '${orderData['totalCarbs']?.toStringAsFixed(1) ?? '0'}g',
                      ),
                      _buildNutritionBadge(
                        'Fats',
                        '${orderData['totalFats']?.toStringAsFixed(1) ?? '0'}g',
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

        Container(
          height: 1,
          color: Colors.grey.withOpacity(0.1),
          margin: const EdgeInsets.symmetric(horizontal: 16),
        ),
      ],
    );
  }

  Widget _buildNutritionBadge(String label, String value) {
    return Column(
      children: [
        Text(
          value,
          style: GoogleFonts.poppins(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: Colors.grey[700],
          ),
        ),
        Text(
          label,
          style: GoogleFonts.poppins(fontSize: 8, color: Colors.grey[500]),
        ),
      ],
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'completed':
      case 'delivered':
        return Colors.green;
      case 'pending':
        return Colors.orange;
      case 'preparing':
        return Colors.blue;
      case 'cancelled':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }
}
