import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'account_management.dart';
import 'membership_page.dart';
import 'connections_page.dart';
import 'notifications_settings_page.dart';
import 'tnc.dart';
import '/services/user_service.dart';
import '/services/community_service.dart';
import 'package:packed42/presentation/providers/refresh_service.dart';
import 'package:packed42/login_page.dart';
import 'dart:async';
import 'dart:convert';
import '../Profile/Admin/admin_dashboard_screen.dart';
import '../scaling_utils.dart';
import 'package:google_fonts/google_fonts.dart';

class Profile extends StatefulWidget {
  final void Function(int tabIndex)? onNavigate;

  const Profile({super.key, this.onNavigate});

  @override
  State<Profile> createState() => _ProfileState();
}

class _ProfileState extends State<Profile> {
  int _ordersThisMonth = 0;
  int _totalOrders = 0;
  final int _orderTarget = 20;
  bool _isLoading = true;
  bool _isGuest = true;
  int _connectionsCount = 0;
  bool _needsVerification = false;
  bool _isAdmin = false;
  String _displayName = '';
  String _userEmail = '';
  String _friendCode = '';
  String _photoBase64 = '';
  StreamSubscription<QuerySnapshot>? _ordersSubscription;
  StreamSubscription<QuerySnapshot>? _friendsSubscription;
  StreamSubscription<DocumentSnapshot>? _adminStatusSubscription;
  StreamSubscription<QuerySnapshot>? _totalOrdersSubscription;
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
    _ordersSubscription?.cancel();
    _friendsSubscription?.cancel();
    _adminStatusSubscription?.cancel();
    _totalOrdersSubscription?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final isGuest = await UserService.isGuestUser(user.uid);

      // Fetch display name, email, friend code, and admin status — one read
      bool isAdmin = false;
      try {
        final userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();
        isAdmin = userDoc.exists && userDoc.data()?['isAdmin'] == true;
        if (mounted) {
          setState(() {
            _displayName =
                userDoc.data()?['username'] ??
                userDoc.data()?['realName'] ??
                user.displayName ??
                'User';
            _userEmail = user.email ?? '';
            _friendCode = userDoc.data()?['friendCode'] ?? '';
            _photoBase64 = userDoc.data()?['photoBase64'] ?? '';
          });
        }
      } catch (_) {}

      setState(() {
        _isGuest = isGuest;
        _isAdmin = isAdmin;
        _needsVerification = !isGuest && !user.emailVerified;
      });

      if (!isGuest) {
        _setupOrdersStream(user.uid);
        _setupTotalOrdersStream(user.uid);
        _setupFriendsStream(user.uid);
        _setupAdminStatusStream(user.uid);
      } else {
        setState(() {
          _isLoading = false;
          _connectionsCount = 0;
          _displayName = 'Guest';
          _userEmail = '';
        });
      }
    } else {
      setState(() {
        _isLoading = false;
        _isGuest = true;
        _connectionsCount = 0;
        _isAdmin = false;
        _displayName = 'Guest';
        _userEmail = '';
      });
    }
  }

  void _setupAdminStatusStream(String userId) {
    _adminStatusSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(userId)
        .snapshots()
        .listen((snapshot) {
          if (mounted) {
            setState(() {
              _isAdmin = snapshot.exists && snapshot.data()?['isAdmin'] == true;
            });
          }
        });
  }

  void _setupOrdersStream(String userId) {
    final firstDayOfMonth = DateTime(
      DateTime.now().year,
      DateTime.now().month,
      1,
    );

    _ordersSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(userId)
        .collection('orders')
        .where(
          'date',
          isGreaterThanOrEqualTo: firstDayOfMonth.toIso8601String(),
        )
        .where(
          'status',
          whereIn: ['confirmed', 'preparing', 'out_for_delivery', 'delivered'],
        )
        .snapshots()
        .listen(
          (snapshot) {
            if (mounted) {
              setState(() {
                _ordersThisMonth = snapshot.docs.length;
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

  void _setupTotalOrdersStream(String userId) {
    _totalOrdersSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(userId)
        .collection('orders')
        .where(
          'status',
          whereIn: ['confirmed', 'preparing', 'out_for_delivery', 'delivered'],
        )
        .snapshots()
        .listen((snapshot) {
          if (mounted) setState(() => _totalOrders = snapshot.docs.length);
        }, onError: (_) {});
  }

  void _setupFriendsStream(String userId) {
    final communityService = CommunityService();
    _friendsSubscription = communityService
        .getUserFriends(userId)
        .listen(
          (snapshot) {
            if (mounted) {
              setState(() {
                _connectionsCount = snapshot.docs.length;
                _isLoading = false;
              });
            }
          },
          onError: (error) {
            if (mounted) {
              setState(() {
                _connectionsCount = 0;
                _isLoading = false;
              });
            }
          },
        );
  }

  Future<void> _signOut(BuildContext context) async {
    try {
      await FirebaseAuth.instance.signOut();
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => LoginPage(backgroundColor: Colors.white),
        ),
        (route) => false,
      );
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Logged out successfully')));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error signing out: ${e.toString()}')),
      );
    }
  }

  void _showLogoutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Log Out',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(18.0),
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          'Are you sure you want to log out?',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(14.0),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Cancel',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(14.0),
              ),
            ),
          ),
          TextButton(
            onPressed: () => _signOut(context),
            child: Text(
              'Log Out',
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

  @override
  Widget build(BuildContext context) {
    // Initialize scaling utils
    ScalingUtils.initializeWithContext(context);

    final double progress = _ordersThisMonth / _orderTarget;
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.only(
            top:
                ScalingUtils.screenHeight * ScalingUtils.scaledTopPaddingFactor,
            left:
                ScalingUtils.screenWidth * ScalingUtils.scaledSidePaddingFactor,
            right:
                ScalingUtils.screenWidth *
                ScalingUtils.scaledRightPaddingFactor,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    "Profile",
                    style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(40.0),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (_isAdmin) ...[
                    SizedBox(width: ScalingUtils.getResponsiveDimension(10)),
                    GestureDetector(
                      onTap: () => _navigateToAdminDashboard(context),
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: ScalingUtils.getResponsiveDimension(12),
                          vertical: ScalingUtils.getResponsiveDimension(6),
                        ),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade700,
                          borderRadius: BorderRadius.circular(
                            ScalingUtils.getResponsiveDimension(8),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.admin_panel_settings,
                              size: ScalingUtils.getResponsiveDimension(16),
                              color: Colors.white,
                            ),
                            SizedBox(
                              width: ScalingUtils.getResponsiveDimension(6),
                            ),
                            Text(
                              "ADMIN",
                              style: TextStyle(
                                fontSize: ScalingUtils.getResponsiveFontSize(
                                  12.0,
                                ),
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              SizedBox(
                height:
                    ScalingUtils.screenHeight *
                    ScalingUtils.scaledSmallSpacingFactor,
              ),
              Text(
                _isAdmin ? "Admin Profile" : "Your Profile",
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(15.0),
                  color: const Color.fromARGB(255, 64, 63, 63),
                  fontWeight: FontWeight.w400,
                ),
              ),
              SizedBox(
                height:
                    ScalingUtils.screenHeight *
                    ScalingUtils.scaledLargeSpacingFactor,
              ),

              // PROFILE IDENTITY CARD
              GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const AccountManagementPage(),
                  ),
                ),
                child: _buildProfileIdentityCard(user),
              ),
              SizedBox(
                height:
                    ScalingUtils.screenHeight *
                    ScalingUtils.scaledMediumSpacingFactor,
              ),

              // QUICK STATS STRIP
              if (!_isGuest) ...[
                _buildQuickStatsStrip(),
                SizedBox(
                  height:
                      ScalingUtils.screenHeight *
                      ScalingUtils.scaledMediumSpacingFactor,
                ),
              ],

              // REGULAR USER SECTIONS
              GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const MembershipPage(),
                  ),
                ),
                child: _buildMembershipBox(
                  progress: progress,
                  ordersThisMonth: _ordersThisMonth,
                  orderTarget: _orderTarget,
                  isLoading: _isLoading,
                  isGuest: _isGuest,
                ),
              ),
              SizedBox(
                height:
                    ScalingUtils.screenHeight *
                    ScalingUtils.scaledMediumSpacingFactor,
              ),

              GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const ConnectionsPage(),
                  ),
                ),
                child: _buildConnectionsBox(),
              ),
              SizedBox(
                height:
                    ScalingUtils.screenHeight *
                    ScalingUtils.scaledMediumSpacingFactor,
              ),

              // NOTIFICATIONS
              GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const NotificationsSettingsPage(),
                  ),
                ),
                child: _buildSimpleCard(
                  icon: Icons.notifications_outlined,
                  title: 'Notifications',
                  subtitle: 'Meal reminders, tips & updates',
                ),
              ),
              SizedBox(
                height:
                    ScalingUtils.screenHeight *
                    ScalingUtils.scaledMediumSpacingFactor,
              ),

              // SHARE FRIEND CODE
              if (!_isGuest && _friendCode.isNotEmpty) ...[
                _buildFriendCodeCard(),
                SizedBox(
                  height:
                      ScalingUtils.screenHeight *
                      ScalingUtils.scaledMediumSpacingFactor,
                ),
              ],

              GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => SettingsPage(
                      bruneiTimeString: '',
                      backgroundColor: Colors.white,
                    ),
                  ),
                ),
                child: _buildSettingsBox(),
              ),

              // SIGN UP / LOG OUT BUTTONS
              if (user == null) ...[
                SizedBox(
                  height:
                      ScalingUtils.screenHeight *
                      ScalingUtils.scaledLargeSpacingFactor,
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            LoginPage(backgroundColor: Colors.white),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color.fromARGB(255, 255, 120, 52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        ScalingUtils.getResponsiveDimension(12),
                      ),
                    ),
                    padding: EdgeInsets.symmetric(
                      horizontal: ScalingUtils.getResponsiveDimension(24),
                      vertical: ScalingUtils.getResponsiveDimension(12),
                    ),
                  ),
                  child: Text(
                    'Sign Up',
                    style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(15.0),
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              if (user != null) ...[
                SizedBox(
                  height:
                      ScalingUtils.screenHeight *
                      ScalingUtils.scaledLargeSpacingFactor,
                ),
                Center(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          ScalingUtils.getResponsiveDimension(12),
                        ),
                      ),
                      padding: EdgeInsets.symmetric(
                        horizontal: ScalingUtils.getResponsiveDimension(150),
                        vertical: ScalingUtils.getResponsiveDimension(12),
                      ),
                    ),
                    onPressed: () => _showLogoutDialog(context),
                    child: Text(
                      'Log Out',
                      style: GoogleFonts.poppins(
                        fontSize: ScalingUtils.getResponsiveFontSize(15.0),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height:
                      ScalingUtils.screenHeight *
                      ScalingUtils.scaledLargeSpacingFactor,
                ),
                Center(
                  child: Text(
                    'Packed v1.0.0',
                    style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(11.0),
                      color: Colors.grey[400],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _navigateToAdminDashboard(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const AdminDashboardScreen()),
    );
  }

  Widget _buildMembershipBox({
    required double progress,
    required int ordersThisMonth,
    required int orderTarget,
    required bool isLoading,
    required bool isGuest,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(20),
        ),
      ),
      padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.card_membership,
                size: ScalingUtils.getResponsiveDimension(29),
                color: const Color.fromARGB(255, 89, 89, 89),
              ),
              SizedBox(width: ScalingUtils.getResponsiveDimension(12)),
              Expanded(
                child: Text(
                  "Membership",
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(22.0),
                    fontWeight: FontWeight.w600,
                    color: Colors.black,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right,
                color: Colors.grey[400],
                size: ScalingUtils.getResponsiveDimension(22),
              ),
            ],
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(12)),
          Text(
            isGuest ? "Guest Account" : "Silver Member",
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(16.0),
              color: Colors.grey[700],
            ),
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(8)),
          Text(
            isLoading
                ? "Loading orders..."
                : isGuest
                ? "Sign up to track orders"
                : "Orders this month: $ordersThisMonth/$orderTarget",
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(14.0),
              color: Colors.grey[600],
            ),
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(8)),
          isLoading
              ? LinearProgressIndicator(
                  backgroundColor: Colors.grey[300],
                  color: Colors.grey[400],
                  minHeight: ScalingUtils.getResponsiveDimension(8),
                  borderRadius: BorderRadius.circular(
                    ScalingUtils.getResponsiveDimension(4),
                  ),
                )
              : LinearProgressIndicator(
                  value: progress,
                  backgroundColor: Colors.grey[300],
                  color: isGuest ? Colors.grey[400] : Colors.black,
                  minHeight: ScalingUtils.getResponsiveDimension(8),
                  borderRadius: BorderRadius.circular(
                    ScalingUtils.getResponsiveDimension(4),
                  ),
                ),
          if (isGuest) SizedBox(height: ScalingUtils.getResponsiveDimension(8)),
          if (isGuest)
            Text(
              "Available for registered members",
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(12.0),
                color: Colors.grey[500],
                fontStyle: FontStyle.italic,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildConnectionsBox() {
    return StreamBuilder<QuerySnapshot>(
      stream: CommunityService().getUserFriends(
        FirebaseAuth.instance.currentUser?.uid ?? '',
      ),
      builder: (context, snapshot) {
        final connectionsCount = snapshot.data?.docs.length ?? 0;

        return Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(
              ScalingUtils.getResponsiveDimension(20),
            ),
          ),
          padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.people,
                    size: ScalingUtils.getResponsiveDimension(27),
                    color: const Color.fromARGB(255, 89, 89, 89),
                  ),
                  SizedBox(width: ScalingUtils.getResponsiveDimension(9)),
                  Expanded(
                    child: Text(
                      "Connections",
                      style: GoogleFonts.poppins(
                        fontSize: ScalingUtils.getResponsiveFontSize(22.0),
                        fontWeight: FontWeight.w600,
                        color: Colors.black,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right,
                    color: Colors.grey[400],
                    size: ScalingUtils.getResponsiveDimension(22),
                  ),
                ],
              ),
              SizedBox(height: ScalingUtils.getResponsiveDimension(12)),
              Text(
                snapshot.connectionState == ConnectionState.waiting
                    ? "Loading connections..."
                    : snapshot.hasError
                    ? "Error loading connections"
                    : "$connectionsCount friends connected",
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(16.0),
                  color: Colors.grey[700],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSettingsBox() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(20),
        ),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: ScalingUtils.getResponsiveDimension(16),
        vertical: ScalingUtils.getResponsiveDimension(14),
      ),
      child: Row(
        children: [
          Icon(
            Icons.description_outlined,
            size: ScalingUtils.getResponsiveDimension(27),
            color: const Color.fromARGB(255, 89, 89, 89),
          ),
          SizedBox(width: ScalingUtils.getResponsiveDimension(12)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Terms of Use",
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(20.0),
                    fontWeight: FontWeight.w600,
                    color: Colors.black,
                  ),
                ),
                Text(
                  'Privacy policy & legal info',
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(14.0),
                    color: Colors.grey[500],
                  ),
                ),
              ],
            ),
          ),
          Icon(
            Icons.chevron_right,
            color: Colors.grey[400],
            size: ScalingUtils.getResponsiveDimension(22),
          ),
        ],
      ),
    );
  }

  // ─── NEW WIDGETS ────────────────────────────────────────────────────────────

  Widget _buildProfileIdentityCard(User? user) {
    final initials = _displayName.isNotEmpty
        ? _displayName
              .trim()
              .split(' ')
              .map((w) => w.isNotEmpty ? w[0] : '')
              .take(2)
              .join()
              .toUpperCase()
        : '?';

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(20),
        ),
      ),
      padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16)),
      child: Row(
        children: [
          // Avatar circle
          _photoBase64.isNotEmpty
              ? ClipOval(
                  child: Image.memory(
                    base64Decode(_photoBase64),
                    width: ScalingUtils.getResponsiveDimension(60),
                    height: ScalingUtils.getResponsiveDimension(60),
                    fit: BoxFit.cover,
                  ),
                )
              : Container(
                  width: ScalingUtils.getResponsiveDimension(60),
                  height: ScalingUtils.getResponsiveDimension(60),
                  decoration: const BoxDecoration(
                    color: Color.fromARGB(255, 233, 96, 17),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    initials,
                    style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(22.0),
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
          SizedBox(width: ScalingUtils.getResponsiveDimension(14)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _displayName.isEmpty ? 'Guest' : _displayName,
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(18.0),
                          fontWeight: FontWeight.w600,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (_isAdmin)
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: ScalingUtils.getResponsiveDimension(6),
                          vertical: ScalingUtils.getResponsiveDimension(2),
                        ),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade700,
                          borderRadius: BorderRadius.circular(
                            ScalingUtils.getResponsiveDimension(6),
                          ),
                        ),
                        child: Text(
                          'Admin',
                          style: GoogleFonts.poppins(
                            fontSize: ScalingUtils.getResponsiveFontSize(10.0),
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                if (_userEmail.isNotEmpty)
                  Text(
                    _userEmail,
                    style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(12.0),
                      color: Colors.grey[500],
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                if (_needsVerification)
                  Padding(
                    padding: EdgeInsets.only(
                      top: ScalingUtils.getResponsiveDimension(4),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          size: ScalingUtils.getResponsiveDimension(13),
                          color: Colors.orange,
                        ),
                        SizedBox(width: ScalingUtils.getResponsiveDimension(4)),
                        Text(
                          'Email not verified',
                          style: GoogleFonts.poppins(
                            fontSize: ScalingUtils.getResponsiveFontSize(11.0),
                            color: Colors.orange,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (_isGuest)
                  Padding(
                    padding: EdgeInsets.only(
                      top: ScalingUtils.getResponsiveDimension(4),
                    ),
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: ScalingUtils.getResponsiveDimension(8),
                        vertical: ScalingUtils.getResponsiveDimension(2),
                      ),
                      decoration: BoxDecoration(
                        color: Colors.grey[200],
                        borderRadius: BorderRadius.circular(
                          ScalingUtils.getResponsiveDimension(6),
                        ),
                      ),
                      child: Text(
                        'Guest Account',
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(11.0),
                          color: Colors.grey[600],
                        ),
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

  Widget _buildQuickStatsStrip() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(20),
        ),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: ScalingUtils.getResponsiveDimension(8),
        vertical: ScalingUtils.getResponsiveDimension(14),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _buildStatCell(
            icon: Icons.shopping_bag_outlined,
            label: 'Total Orders',
            value: _isLoading ? '—' : '$_totalOrders',
          ),
          _buildStatDivider(),
          _buildStatCell(
            icon: Icons.people_outline,
            label: 'Friends',
            value: _isLoading ? '—' : '$_connectionsCount',
          ),
          _buildStatDivider(),
          _buildStatCell(
            icon: Icons.local_fire_department_outlined,
            label: 'This Month',
            value: _isLoading ? '—' : '$_ordersThisMonth',
          ),
        ],
      ),
    );
  }

  Widget _buildStatCell({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Expanded(
      child: Column(
        children: [
          Icon(
            icon,
            color: const Color.fromARGB(255, 233, 96, 17),
            size: ScalingUtils.getResponsiveDimension(22),
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(4)),
          Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(18.0),
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(11.0),
              color: Colors.grey[500],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatDivider() {
    return Container(
      width: 1,
      height: ScalingUtils.getResponsiveDimension(48),
      color: Colors.grey[200],
    );
  }

  Widget _buildSimpleCard({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(20),
        ),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: ScalingUtils.getResponsiveDimension(16),
        vertical: ScalingUtils.getResponsiveDimension(14),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            size: ScalingUtils.getResponsiveDimension(27),
            color: const Color.fromARGB(255, 89, 89, 89),
          ),
          SizedBox(width: ScalingUtils.getResponsiveDimension(12)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(20.0),
                    fontWeight: FontWeight.w600,
                    color: Colors.black,
                  ),
                ),
                Text(
                  subtitle,
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(14.0),
                    color: Colors.grey[500],
                  ),
                ),
              ],
            ),
          ),
          Icon(
            Icons.chevron_right,
            color: Colors.grey[400],
            size: ScalingUtils.getResponsiveDimension(22),
          ),
        ],
      ),
    );
  }

  Widget _buildFriendCodeCard() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(20),
        ),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: ScalingUtils.getResponsiveDimension(16),
        vertical: ScalingUtils.getResponsiveDimension(14),
      ),
      child: Row(
        children: [
          Icon(
            Icons.link,
            size: ScalingUtils.getResponsiveDimension(27),
            color: const Color.fromARGB(255, 89, 89, 89),
          ),
          SizedBox(width: ScalingUtils.getResponsiveDimension(12)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Invite Friends',
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(20.0),
                    fontWeight: FontWeight.w600,
                    color: Colors.black,
                  ),
                ),
                Row(
                  children: [
                    Text(
                      _friendCode,
                      style: GoogleFonts.poppins(
                        fontSize: ScalingUtils.getResponsiveFontSize(13.0),
                        color: const Color.fromARGB(255, 233, 96, 17),
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.5,
                      ),
                    ),
                    SizedBox(width: ScalingUtils.getResponsiveDimension(8)),
                    GestureDetector(
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: _friendCode));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Friend code copied!'),
                            duration: Duration(seconds: 2),
                          ),
                        );
                      },
                      child: Icon(
                        Icons.copy,
                        size: ScalingUtils.getResponsiveDimension(16),
                        color: Colors.grey[500],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
