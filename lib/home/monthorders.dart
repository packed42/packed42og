import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../scaling_utils.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:packed42/login_page.dart';
import 'package:intl/intl.dart';

class InteractableBoxAD extends StatefulWidget {
  final void Function(int tabIndex) onNavigate;

  const InteractableBoxAD({super.key, required this.onNavigate});

  @override
  State<InteractableBoxAD> createState() => _InteractableBoxADState();
}

class _InteractableBoxADState extends State<InteractableBoxAD> {
  final int _targetOrders = 20;
  bool _isGuest = true;
  late double boxWidth;
  late double boxHeight;
  Stream<QuerySnapshot>? _ordersStream;

  @override
  void initState() {
    super.initState();
    boxWidth = 0;
    boxHeight = 0;
    final user = FirebaseAuth.instance.currentUser;
    _isGuest = user?.isAnonymous ?? true;
    if (!_isGuest && user != null) {
      final firstDayOfMonth = DateTime(
        DateTime.now().year,
        DateTime.now().month,
        1,
      );
      _ordersStream = FirebaseFirestore.instance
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
          )
          .snapshots();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Initialize scaling utils with context first
    ScalingUtils.initializeWithContext(context);

    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;

    boxWidth = screenWidth * 0.4;
    boxHeight = screenHeight * 0.12;

    if (_isGuest) {
      return _buildGuestBox(boxWidth, boxHeight);
    }

    return StreamBuilder<QuerySnapshot>(
      stream: _ordersStream,
      builder: (context, snapshot) {
        int currentOrders = 0;
        bool isLoading = snapshot.connectionState == ConnectionState.waiting;

        if (snapshot.hasData) {
          currentOrders = snapshot.data!.docs.length;
        }

        double progress = currentOrders / _targetOrders;
        if (progress > 1.0) progress = 1.0;

        if (!isLoading && currentOrders >= _targetOrders) {
          return _buildMiniPremiumCard(boxWidth, boxHeight);
        } else {
          return _buildMiniStandardCard(
            isLoading,
            currentOrders,
            progress,
            boxWidth,
            boxHeight,
          );
        }
      },
    );
  }

  Widget _buildMiniStandardCard(
    bool isLoading,
    int currentOrders,
    double progress,
    double boxWidth,
    double boxHeight,
  ) {
    final remaining = _targetOrders - currentOrders;

    // Calculate responsive sizes using ScalingUtils
    final padding = ScalingUtils.getResponsiveDimension(boxWidth * 0.05);

    return SizedBox(
      width: boxWidth,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                const Color.fromARGB(255, 255, 255, 255),
                const Color.fromARGB(255, 188, 188, 188),
                const Color.fromARGB(255, 255, 255, 255),
              ],
            ),
            borderRadius: BorderRadius.circular(
              ScalingUtils.getResponsiveDimension(6),
            ), // Use scaling
            boxShadow: [
              BoxShadow(
                color: const Color.fromARGB(255, 49, 49, 49).withOpacity(0.2),
                blurRadius: 5,
                spreadRadius: 1,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(
                ScalingUtils.getResponsiveDimension(12),
              ), // Use scaling
              splashColor: Colors.orange.shade300.withOpacity(0.3),
              onTap: () => widget.onNavigate(0),
              child: Padding(
                padding: EdgeInsets.all(padding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'PACKED',
                          style: GoogleFonts.poppins(
                            fontSize: ScalingUtils.getResponsiveFontSize(14.0),
                            color: Colors.grey[800],
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.5,
                          ),
                        ),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: padding * 0.6,
                            vertical: padding * 0.3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.grey[200],
                            borderRadius: BorderRadius.circular(
                              ScalingUtils.getResponsiveDimension(8),
                            ), // Use scaling
                            border: Border.all(
                              color: Colors.grey.withOpacity(0.2),
                            ),
                          ),
                          child: Text(
                            'STANDARD',
                            style: GoogleFonts.poppins(
                              fontSize: ScalingUtils.getResponsiveFontSize(
                                10.0,
                              ),
                              color: Colors.grey[800],
                              fontWeight: FontWeight.w600,
                              letterSpacing: 1,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: boxHeight * 0.12),
                    if (isLoading)
                      SizedBox(
                        height: boxHeight * 0.08,
                        child: LinearProgressIndicator(
                          backgroundColor: Colors.grey[300],
                        ),
                      )
                    else
                      LinearProgressIndicator(
                        value: progress,
                        backgroundColor: Colors.grey.shade800.withOpacity(0.5),
                        color: const Color.fromARGB(255, 0, 0, 0),
                        minHeight: boxHeight * 0.06,
                        borderRadius: BorderRadius.circular(
                          ScalingUtils.getResponsiveDimension(10),
                        ), // Use scaling
                      ),
                    SizedBox(height: boxHeight * 0.09),
                    Text(
                      isLoading
                          ? "Loading..."
                          : "$currentOrders / $_targetOrders",
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w600,
                        fontSize: ScalingUtils.getResponsiveFontSize(12.0),
                        color: Colors.grey[800],
                      ),
                    ),
                    SizedBox(height: boxHeight * 0.04),
                    Text(
                      isLoading ? "" : "$remaining orders until Premium",
                      style: GoogleFonts.poppins(
                        fontSize: ScalingUtils.getResponsiveFontSize(13.0),
                        color: Colors.grey[700],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMiniPremiumCard(double boxWidth, double boxHeight) {
    final now = DateTime.now();
    final expiryDate = DateTime(now.year, now.month + 2, 0);
    final expiryStr = DateFormat('MMM/yy').format(expiryDate);

    // Calculate responsive sizes using ScalingUtils
    final smallFontSize = ScalingUtils.getResponsiveFontSize(boxHeight * 0.09);
    final padding = ScalingUtils.getResponsiveDimension(boxWidth * 0.05);

    return SizedBox(
      width: boxWidth,
      height: boxHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF2D2D2D), Color(0xFF1A1A1A), Color(0xFF2D2D2D)],
            ),
            borderRadius: BorderRadius.circular(
              ScalingUtils.getResponsiveDimension(6),
            ), // Use scaling
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.3),
                blurRadius: 5,
                spreadRadius: 1,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(
                ScalingUtils.getResponsiveDimension(12),
              ), // Use scaling
              splashColor: Colors.white.withOpacity(0.2),
              onTap: () => widget.onNavigate(0),
              child: Padding(
                padding: EdgeInsets.all(padding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'PACKED\n42',
                          style: GoogleFonts.poppins(
                            fontSize: ScalingUtils.getResponsiveFontSize(7.0),
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.5,
                          ),
                        ),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: padding * 0.5,
                            vertical: padding * 0.2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.grey[800],
                            borderRadius: BorderRadius.circular(
                              ScalingUtils.getResponsiveDimension(8),
                            ), // Use scaling
                            border: Border.all(
                              color: Colors.white.withOpacity(0.2),
                            ),
                          ),
                          child: Text(
                            'PREMIUM',
                            style: GoogleFonts.poppins(
                              fontSize: ScalingUtils.getResponsiveFontSize(5.0),
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 1,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: boxHeight * 0.04),
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Icon(
                            Icons.arrow_forward_ios_sharp,
                            size: boxHeight * 0.12,
                            color: Colors.white,
                          ),
                        ],
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Exp',
                          style: GoogleFonts.poppins(
                            fontSize: smallFontSize,
                            color: Colors.white70,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 1,
                          ),
                        ),
                        Text(
                          expiryStr,
                          style: GoogleFonts.poppins(
                            fontSize: smallFontSize,
                            color: Colors.white70,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 1,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGuestBox(double boxWidth, double boxHeight) {
    // Calculate responsive sizes using ScalingUtils
    final titleFontSize = ScalingUtils.getResponsiveFontSize(boxHeight * 0.15);
    final subtextFontSize = ScalingUtils.getResponsiveFontSize(boxHeight * 0.1);
    final iconSize = ScalingUtils.getResponsiveFontSize(boxHeight * 0.25);

    return SizedBox(
      width: boxWidth,
      height: boxHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(
              ScalingUtils.getResponsiveDimension(20),
            ), // Use scaling
            boxShadow: [
              BoxShadow(
                color: Colors.grey.withOpacity(0.1),
                spreadRadius: 1,
                blurRadius: 5,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(
                ScalingUtils.getResponsiveDimension(12),
              ), // Use scaling
              splashColor: Colors.grey.withOpacity(0.1),
              onTap: _showGuestRestrictionDialog,
              child: Opacity(
                opacity: 0.6,
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color.fromARGB(255, 244, 244, 244),
                    borderRadius: BorderRadius.circular(
                      ScalingUtils.getResponsiveDimension(12),
                    ), // Use scaling
                  ),
                  padding: EdgeInsets.all(
                    ScalingUtils.getResponsiveDimension(boxWidth * 0.05),
                  ), // Use scaling
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        "Monthly Orders",
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.bold,
                          fontSize: titleFontSize,
                          color: Colors.grey.shade700,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: boxHeight * 0.04),
                      Icon(
                        Icons.lock_outline,
                        size: iconSize,
                        color: Colors.grey.shade600,
                      ),
                      SizedBox(height: boxHeight * 0.04),
                      Text(
                        "Sign in to view",
                        style: GoogleFonts.poppins(
                          fontSize: subtextFontSize,
                          color: Colors.grey.shade600,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showGuestRestrictionDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            'Sign In Required',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(20), // Use scaling
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Text(
            'You need to sign in to access Monthly Orders and other premium features.',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(16), // Use scaling
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: Text(
                'Cancel',
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(
                    16,
                  ), // Use scaling
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop();
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (context) =>
                        const LoginPage(backgroundColor: Colors.white),
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF7B39),
                foregroundColor: Colors.white,
              ),
              child: Text(
                'Sign In',
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(
                    16,
                  ), // Use scaling
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
