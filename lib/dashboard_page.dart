import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'Menu/menu.dart';
import 'Profile/profile.dart';
import 'home/home.dart';
import 'Nutrition/Nutrition.dart';
import 'Community/community.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:packed42/login_page.dart';
import 'package:packed42/core/date_time_provider.dart';
import 'home/time_based_background.dart';
import 'Menu/menubook.dart';
import 'scaling_utils.dart';

class DashboardPage extends StatefulWidget {
  final String username;
  final String realName;
  final Color backgroundColor;
  final String userId;
  final int initialIndex;
  final bool staySignedIn;

  const DashboardPage({
    super.key,
    required this.username,
    required this.realName,
    required this.backgroundColor,
    required this.userId,
    this.initialIndex = 2,
    this.staySignedIn = false,
  });

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  String _realName = '';

  void setSelectedIndex(int index) {
    if (!mounted) return;
    setState(() => _selectedIndex = index);
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  Future<bool> _isGuestUser() async {
    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userId)
          .get();
      return userDoc.data()?['isGuest'] ?? false;
    } catch (e) {
      return true;
    }
  }

  late int _selectedIndex;
  late PageController _pageController;
  late List<Widget> _pages;
  late List<BottomNavItem> _navItems;
  bool _pagesInitialized = false;

  // ✅ FIX: Removed local CartModel instance.
  // CartModel is now read from the root Provider tree (provided in main.dart).
  // This ensures a single cart state is shared across all tabs.

  final List<MenuItem> _menuItems = [];

  static const _animationDuration = Duration(milliseconds: 200);
  static const _collapsedWidthFactor = 0.08;
  static const _expandedWidthFactor = 0.35;
  static const _indicatorHeightFactor = 0.04;
  static const _navBarHorizontalPaddingFactor = 0.05;
  static const _navBarVerticalPaddingFactor = 0.006;
  static const _navItemHorizontalPaddingFactor = 0.008;
  static const _navItemVerticalPaddingFactor = 0.013;
  static const _indicatorBorderRadiusFactor = 0.035;
  static const _iconSizeFactor = 0.06;

  @override
  void initState() {
    super.initState();
    _selectedIndex = widget.initialIndex;
    _pageController = PageController(initialPage: _selectedIndex);
    _initializeNavItems();
    _pages = [];
    // ✅ FIX: Single load path. Removed the double call to _fetchUserData().
    _loadUserDataAndPages();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _loadUserDataAndPages() async {
    await _fetchUserData();
    await _initializePages();
    if (mounted) setState(() {});
  }

  Future<void> _fetchUserData() async {
    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userId)
          .get();
      if (mounted) {
        setState(() {
          _realName = userDoc.data()?['realName'] ?? widget.realName;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _realName = widget.realName;
        });
      }
    }
  }

  void _initializeNavItems() {
    _navItems = const [
      BottomNavItem(icon: Icons.person, label: 'Profile'),
      BottomNavItem(icon: Icons.pie_chart, label: 'Nutrition'),
      BottomNavItem(icon: Icons.home, label: 'Home'),
      BottomNavItem(icon: Icons.add_box, label: 'Menu'),
      BottomNavItem(icon: Icons.group, label: 'Community'),
    ];
  }

  Future<void> _initializePages() async {
    if (_pagesInitialized) return;
    final isGuest = await _isGuestUser();
    if (!mounted) return;
    setState(() {
      _pagesInitialized = true;
      _pages = [
        const Profile(),
        isGuest ? _buildRestrictedPage('Nutrition') : const Nutrition(),
        Home(
          realName: _realName,
          username: widget.username,
          backgroundColor: widget.backgroundColor,
          onNavigate: _handleNavigation,
          items: _menuItems,
          onItemAdded: (index) async {
            if (kDebugMode) print('Added menu item index: $index');
          },
        ),
        // ✅ FIX: No ChangeNotifierProvider.value(value: _cartModel) wrapper.
        // Menu reads CartModel directly from the root provider tree via context.
        Menu(
          userId: widget.userId,
          onItemAdded: (int index) async {
            if (kDebugMode) print('Added menu item index: $index');
          },
        ),
        isGuest ? _buildRestrictedPage('Community Hub') : const Community(),
      ];
    });
  }

  void _handleNavigation(int index) {
    _onItemTapped(index);
  }

  void _onItemTapped(int index) {
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      setState(() => _selectedIndex = index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    final screenWidth = screenSize.width;
    final screenHeight = screenSize.height;
    ScalingUtils.initializeWithContext(context);

    if (_pages.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: const Center(
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(
              Color.fromARGB(255, 255, 207, 61),
            ),
          ),
        ),
      );
    }

    // ✅ FIX: Removed the MultiProvider(ChangeNotifierProvider.value(_cartModel))
    // wrapper — cart is provided by the root provider in main.dart.
    return PopScope(
      // Never allow the OS back gesture to pop DashboardPage normally.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_selectedIndex != 2) {
          // If not on Home tab, go Home first.
          _pageController.animateToPage(
            2,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut,
          );
        } else if (widget.staySignedIn) {
          // On Home tab + stay-signed-in: exit the app.
          SystemNavigator.pop();
        }
        // If staySignedIn is false and already on Home tab, do nothing
        // (allows OS to handle the back — goes to system home).
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F5F5),
        extendBody: false,
        resizeToAvoidBottomInset: false,
        body: SafeArea(
          top: false,
          bottom: false,
          child: PageView(
            controller: _pageController,
            physics: const ClampingScrollPhysics(),
            onPageChanged: (index) => setState(() => _selectedIndex = index),
            children: _pages.map((p) => KeepAliveWrapper(child: p)).toList(),
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: _buildBottomNavBar(screenWidth, screenHeight, 0),
        ),
      ),
    );
  }

  Widget _buildBottomNavBar(
    double screenWidth,
    double screenHeight,
    double bottomPadding,
  ) {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: screenWidth * _navBarHorizontalPaddingFactor,
        vertical: screenHeight * _navBarVerticalPaddingFactor,
      ),
      child: Container(
        height:
            screenHeight * _indicatorHeightFactor +
            screenHeight * _navItemVerticalPaddingFactor * 2,
        decoration: _buildNavBarDecoration(screenWidth),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: screenWidth * _navItemHorizontalPaddingFactor,
            vertical: screenHeight * _navItemVerticalPaddingFactor,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: List.generate(
              _navItems.length,
              (index) => _buildNavItem(index, screenWidth, screenHeight),
            ),
          ),
        ),
      ),
    );
  }

  BoxDecoration _buildNavBarDecoration(double screenWidth) {
    return BoxDecoration(
      borderRadius: BorderRadius.circular(
        ScalingUtils.getResponsiveDimension(15),
      ),
      color: const Color.fromARGB(255, 233, 96, 17),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.1),
          blurRadius: 8,
          spreadRadius: 1,
          offset: const Offset(0, -2),
        ),
      ],
    );
  }

  Widget _buildNavItem(int index, double screenWidth, double screenHeight) {
    final isSelected = index == _selectedIndex;
    final item = _navItems[index];
    final collapsedWidth = screenWidth * _collapsedWidthFactor;
    final expandedWidth = screenWidth * _expandedWidthFactor;
    final indicatorHeight = screenHeight * _indicatorHeightFactor;

    return AnimatedContainer(
      duration: _animationDuration,
      curve: Curves.easeInOut,
      width: isSelected ? expandedWidth : collapsedWidth,
      height: indicatorHeight,
      decoration: BoxDecoration(
        color: isSelected ? Colors.white : Colors.transparent,
        borderRadius: BorderRadius.circular(
          screenWidth * _indicatorBorderRadiusFactor,
        ),
        boxShadow: isSelected
            ? [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 4,
                  spreadRadius: 1,
                  offset: const Offset(0, 1),
                ),
              ]
            : null,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(
          screenWidth * _indicatorBorderRadiusFactor - 2,
        ),
        onTap: () => _onItemTapped(index),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              item.icon,
              size: screenWidth * _iconSizeFactor,
              color: isSelected ? _getSelectedIconColor() : Colors.white,
            ),
            _buildLabelIfSelected(isSelected, item.label, screenWidth),
          ],
        ),
      ),
    );
  }

  Widget _buildLabelIfSelected(
    bool isSelected,
    String label,
    double screenWidth,
  ) {
    return AnimatedSize(
      duration: _animationDuration,
      curve: Curves.easeInOut,
      child: isSelected
          ? Padding(
              padding: EdgeInsets.only(left: screenWidth * 0.015),
              child: Text(
                label,
                style: GoogleFonts.poppins(
                  color: const Color.fromARGB(255, 233, 96, 17),
                  fontWeight: FontWeight.w700,
                  fontSize: ScalingUtils.getResponsiveFontSize(17),
                ),
              ),
            )
          : const SizedBox.shrink(),
    );
  }

  Color _getSelectedIconColor() {
    return const Color.fromARGB(255, 233, 96, 17);
  }

  Widget _buildRestrictedPage(String featureName) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewPadding.bottom,
          ),
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.lock_outline, size: 64, color: Colors.grey[400]),
                const SizedBox(height: 16),
                Text(
                  'Registered Users Only',
                  style: GoogleFonts.poppins(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey[600],
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 40),
                  child: Text(
                    '$featureName is only available for registered users',
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      color: Colors.grey[500],
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () {
                    final localTime = Provider.of<DateTimeProvider>(
                      context,
                      listen: false,
                    ).localNow;
                    final backgroundColor = getBackgroundColorForHour(
                      localTime.hour,
                    );
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            LoginPage(backgroundColor: backgroundColor),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color.fromARGB(255, 255, 120, 52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'Sign In to Access',
                    style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class BottomNavItem {
  final IconData icon;
  final String label;

  const BottomNavItem({required this.icon, required this.label});
}

/// Keeps a [PageView] child alive so its state is preserved when swiped away.
class KeepAliveWrapper extends StatefulWidget {
  final Widget child;
  const KeepAliveWrapper({required this.child, super.key});

  @override
  State<KeepAliveWrapper> createState() => _KeepAliveWrapperState();
}

class _KeepAliveWrapperState extends State<KeepAliveWrapper>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
