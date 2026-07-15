import 'package:flutter/material.dart';

import 'package:google_fonts/google_fonts.dart';
import '../scaling_utils.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import 'package:packed42/presentation/providers/refresh_service.dart';
import '../services/user_service.dart';
import '/login_page.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class InteractableBoxADi extends StatefulWidget {
  final void Function(int tabIndex) onNavigate;

  const InteractableBoxADi({super.key, required this.onNavigate});

  @override
  State<InteractableBoxADi> createState() => _InteractableBoxADiState();
}

class _InteractableBoxADiState extends State<InteractableBoxADi> {
  bool _isLoading = true;
  bool _isGuest = true;
  int _mealsLoggedToday = 0;
  RefreshService? _cachedRefreshService;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final refreshService = Provider.of<RefreshService>(context, listen: false);
    if (_cachedRefreshService != refreshService) {
      _cachedRefreshService?.removeListener(_loadData);
      _cachedRefreshService = refreshService;
      _cachedRefreshService!.addListener(_loadData);
    }
  }

  @override
  void dispose() {
    _cachedRefreshService?.removeListener(_loadData);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _isLoading = true;
    _isGuest = true;
    _mealsLoggedToday = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadData();
    });
  }

  Future<void> _loadData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final isGuest = await UserService.isGuestUser(user.uid);

      if (isGuest) {
        if (mounted) {
          setState(() {
            _isGuest = true;
            _mealsLoggedToday = 0;
            _isLoading = false;
          });
        }
        return;
      }

      await _loadMealLoggingData(user.uid);

      if (mounted) {
        setState(() {
          _isGuest = false;
          _isLoading = false;
        });
      }
    } else if (mounted) {
      setState(() {
        _isLoading = false;
        _isGuest = true;
        _mealsLoggedToday = 0;
      });
    }
  }

  Future<void> _loadMealLoggingData(String userId) async {
    try {
      final today = DateTime.now();
      final startOfDay = DateTime(today.year, today.month, today.day);

      final mealsSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('loggedMeals')
          .where('timestamp', isGreaterThan: startOfDay)
          .orderBy('timestamp', descending: true)
          .get();

      Map<String, List<dynamic>> loggedMeals = {
        'Breakfast': [],
        'Lunch': [],
        'Dinner': [],
      };

      for (var doc in mealsSnapshot.docs) {
        final data = doc.data();
        final mealType = data['mealType'] as String?;
        if (mealType != null && loggedMeals.containsKey(mealType)) {
          loggedMeals[mealType]!.add(data);
        }
      }

      if (mounted) {
        setState(() {
          _mealsLoggedToday = mealsSnapshot.docs.length;
        });
      }
    } catch (e) {
      debugPrint('Error loading meal logging data: $e');
    }
  }

  String _getCurrentMealTime() {
    final now = DateTime.now();
    final currentHour = now.hour;

    if (currentHour >= 6 && currentHour < 11) {
      return 'Breakfast';
    } else if (currentHour >= 11 && currentHour < 17) {
      return 'Lunch';
    } else if (currentHour >= 17 && currentHour < 23) {
      return 'Dinner';
    } else {
      return 'Meals';
    }
  }

  String _getCurrentMealIcon() {
    final now = DateTime.now();
    final currentHour = now.hour;

    if (currentHour >= 6 && currentHour < 11) {
      return '☀️';
    } else if (currentHour >= 11 && currentHour < 17) {
      return '🌤️';
    } else if (currentHour >= 17 && currentHour < 23) {
      return '🌙';
    } else {
      return '🍽️';
    }
  }

  Color _getCurrentMealColor() {
    final now = DateTime.now();
    final currentHour = now.hour;

    if (currentHour >= 6 && currentHour < 11) {
      return const Color.fromARGB(255, 255, 170, 23);
    } else if (currentHour >= 11 && currentHour < 17) {
      return const Color.fromARGB(255, 140, 112, 85);
    } else if (currentHour >= 17 && currentHour < 23) {
      return const Color.fromARGB(255, 0, 62, 96);
    } else {
      return const Color.fromARGB(255, 100, 100, 100);
    }
  }

  bool _isMealTimeActive() {
    final now = DateTime.now();
    final currentHour = now.hour;

    if (currentHour >= 6 && currentHour < 11) return true;
    if (currentHour >= 11 && currentHour < 17) return true;
    if (currentHour >= 17 && currentHour < 23) return true;

    return false;
  }

  String _getCounterMessage() {
    if (_isGuest) {
      return "Sign up to track";
    } else if (_mealsLoggedToday == 0) {
      return "No meals logged";
    } else if (_mealsLoggedToday == 1) {
      return "1 meal logged";
    } else {
      return "$_mealsLoggedToday meals logged";
    }
  }

  String _getSubtitleMessage() {
    final currentMeal = _getCurrentMealTime();

    if (_isGuest) {
      return "Available for users";
    } else if (_mealsLoggedToday == 0) {
      if (_isMealTimeActive()) {
        return "Log your $currentMeal now!";
      } else {
        return "Ready for next meal";
      }
    } else if (_mealsLoggedToday == 1) {
      return "Great start!";
    } else if (_mealsLoggedToday == 2) {
      return "Keep it up!";
    } else if (_mealsLoggedToday >= 3) {
      return "Excellent!";
    } else {
      return "Track your meals";
    }
  }

  void _showGuestRestrictionDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('User Feature', style: GoogleFonts.poppins()),
        content: Text(
          'Meal logging is only available for registered users. '
          'Sign up to track your meals, build healthy habits, and monitor your eating patterns!',
          style: GoogleFonts.poppins(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancel', style: GoogleFonts.poppins()),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => LoginPage(
                    backgroundColor: const Color.fromARGB(255, 255, 255, 255),
                  ),
                ),
              );
            },
            child: Text('Sign Up', style: GoogleFonts.poppins()),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ScalingUtils.initializeWithContext(context);
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;

    // Responsive sizing
    final boxWidth = screenWidth * 0.38; // 38% of screen width
    final boxHeight = screenHeight * 0.12; // 12% of screen height

    final counterMessage = _getCounterMessage();
    final subtitleMessage = _getSubtitleMessage();
    final currentMealIcon = _getCurrentMealIcon();
    final currentMealColor = _getCurrentMealColor();

    // Calculate responsive sizes

    final padding = boxWidth * 0.05;

    return Container(
      width: double.infinity, // This will max out the width safely
      constraints: BoxConstraints(
        maxWidth: boxWidth * 1.05, // But respect the maximum width constraint
      ),
      height: boxHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Container(
          decoration: BoxDecoration(
            color: currentMealColor,
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                color: currentMealColor.withOpacity(0.6),
                spreadRadius: 1,
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              splashColor: _isGuest
                  ? Colors.grey.withOpacity(0.1)
                  : Colors.white.withOpacity(0.2),
              onTap: () {
                if (_isGuest) {
                  _showGuestRestrictionDialog();
                } else {
                  widget.onNavigate(1);
                }
              },
              child: Container(
                padding: EdgeInsets.all(padding),
                alignment: Alignment.center,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.start,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          "Meal Logging",
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.bold,
                            fontSize: ScalingUtils.getResponsiveFontSize(19.0),
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          currentMealIcon,
                          style: TextStyle(
                            fontSize: ScalingUtils.getResponsiveFontSize(23.0),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: boxHeight * 0.01),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            counterMessage,
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w600,
                              fontSize: ScalingUtils.getResponsiveFontSize(
                                12.0,
                              ),
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Spacer(),
                    SizedBox(height: boxHeight * 0.04),
                    Text(
                      _isLoading ? "Loading..." : subtitleMessage,
                      style: GoogleFonts.poppins(
                        fontSize: ScalingUtils.getResponsiveFontSize(13.0),
                        color: Colors.white.withOpacity(0.9),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (!_isGuest && _mealsLoggedToday > 0) ...[
                      SizedBox(height: boxHeight * 0.02),
                      Text(
                        "${_getCurrentMealTime()} time",
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(13.0),
                          color: Colors.white.withOpacity(0.7),
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ] else if (!_isGuest) ...[
                      SizedBox(height: boxHeight * 0.02),
                      Text(
                        "Tap to log meals",
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(13.0),
                          color: Colors.white.withOpacity(0.7),
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
