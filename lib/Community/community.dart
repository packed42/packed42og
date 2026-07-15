import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import '../scaling_utils.dart';
import '/services/user_service.dart';
import '/services/community_service.dart';
import 'dart:async';
import 'dart:convert';
import 'package:provider/provider.dart';
import 'package:packed42/presentation/providers/refresh_service.dart';
import 'profile_view.dart';
import 'challenges.dart';
import 'events.dart';
import 'dart:io';
import 'package:intl/intl.dart';

class Community extends StatefulWidget {
  const Community({super.key});

  @override
  State<Community> createState() => _CommunityState();
}

class _CommunityState extends State<Community> with TickerProviderStateMixin {
  final User? _currentUser = FirebaseAuth.instance.currentUser;
  late CommunityService _communityService;
  final TextEditingController _postController = TextEditingController();
  final TextEditingController _friendSearchController = TextEditingController();
  final TextEditingController _friendCodeController = TextEditingController();
  OverlayEntry? _overlayEntry;
  // ignore: unused_field
  final GlobalKey _friendBoxKey = GlobalKey();
  Timer? _overlayTimer;
  final Map<String, AnimationController> _animationControllers = {};
  final Map<String, bool> _isTapped = {};
  Timer? _statusUpdateTimer;

  // Add this at the top of your _CommunityState class

  Timer? _eventsWindowTimer;
  Timer? _challengesWindowTimer;
  int _currentEventWindowIndex = 0;
  int _currentChallengeWindowIndex = 0;
  late PageController _eventPageController;
  late PageController _challengePageController;

  // Post creation state
  String _currentUserPhotoBase64 = '';
  RefreshService? _cachedRefreshService;

  // Update initState to initialize animations
  @override
  void initState() {
    super.initState();
    _communityService = CommunityService();
    _eventPageController = PageController(initialPage: 0);
    _challengePageController = PageController(initialPage: 0);
    _startStatusUpdates();
    _loadCurrentUserPhoto();
    // Debug activities
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_currentUser != null) {
        _debugActivityImagesInCommunity();

        debugFriendActivities(_currentUser.uid);
        _communityService.debugAllActivities(_currentUser.uid);
      }
    });
  }

  Future<void> _loadCurrentUserPhoto() async {
    if (_currentUser == null) return;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(_currentUser!.uid)
          .get();
      final photo = doc.data()?['photoBase64'] as String? ?? '';
      if (mounted) setState(() => _currentUserPhotoBase64 = photo);
    } catch (_) {}
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final rs = Provider.of<RefreshService>(context, listen: false);
    if (_cachedRefreshService != rs) {
      _cachedRefreshService?.removeListener(_loadCurrentUserPhoto);
      _cachedRefreshService = rs;
      _cachedRefreshService!.addListener(_loadCurrentUserPhoto);
    }
  }

  @override
  void dispose() {
    _cachedRefreshService?.removeListener(_loadCurrentUserPhoto);
    _postController.dispose();
    _friendSearchController.dispose();
    _friendCodeController.dispose();
    _removeOverlay();
    // Dispose all animation controllers
    _animationControllers.forEach((key, controller) => controller.dispose());
    _animationControllers.clear();
    _overlayTimer?.cancel();
    _statusUpdateTimer?.cancel();
    // Remove these oscillation controllers as they're no longer used
    _eventsWindowTimer?.cancel();
    _challengesWindowTimer?.cancel();
    _eventPageController.dispose();
    _challengePageController.dispose();
    _updateUserStatus(false);
    super.dispose();
  }

  // Start periodic status updates
  void _startStatusUpdates() {
    // Update status immediately when component loads
    _updateUserStatus(true);

    // Update status every 2 minutes while user is active
    _statusUpdateTimer = Timer.periodic(const Duration(minutes: 2), (timer) {
      _updateUserStatus(true);
    });
  }

  void _debugActivityImagesInCommunity() {
    print('🔍 DEBUGGING COMMUNITY ACTIVITY IMAGES');

    // Listen to activities stream
    final stream = _communityService.getFriendActivitiesSimple(
      _currentUser!.uid,
    );
    stream.listen((snapshot) {
      print('📋 Total activities: ${snapshot.docs.length}');

      for (var doc in snapshot.docs) {
        final data = doc.data() as Map<String, dynamic>;
        if (data['type'] == 'post' || data['type'] == 'meal_post') {
          print('🎯 Activity found:');
          print('   - Type: ${data['type']}');
          print('   - Content: ${data['content']}');
          print('   - Username: ${data['username']}');
          print('   - Meal Image URL: ${data['mealImageUrl']}');
          print('   - Meal Image Path: ${data['mealImagePath']}');
          print('   - Has Image URL: ${data['mealImageUrl'] != null}');
          print('   - Has Image Path: ${data['mealImagePath'] != null}');
          print('   ---');
        }
      }
    });
  }

  // Update user's online status in Firestore
  Future<void> _updateUserStatus(bool isOnline) async {
    if (_currentUser == null) return;

    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(_currentUser.uid)
          .update({
            'lastActive': FieldValue.serverTimestamp(),
            'isOnline': isOnline,
          });
    } catch (e) {
      debugPrint('Error updating user status: $e');
    }
  }

  // Check if user is online (active in last 5 minutes)
  bool _isUserOnline(Timestamp? lastActive) {
    if (lastActive == null) return false;

    final lastActiveTime = lastActive.toDate();
    final now = DateTime.now();
    final difference = now.difference(lastActiveTime);

    return difference.inMinutes <= 5;
  }

  // Get status text based on last active time
  String _getStatusText(Timestamp? lastActive, bool isOnline) {
    if (isOnline) {
      return 'Online now';
    }

    if (lastActive == null) {
      return 'Never active';
    }

    final lastActiveTime = lastActive.toDate();
    final now = DateTime.now();
    final difference = now.difference(lastActiveTime);

    if (difference.inMinutes < 1) {
      return 'Just now';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h ago';
    } else {
      return '${difference.inDays}d ago';
    }
  }

  void _removeOverlay() {
    if (_overlayEntry != null) {
      _overlayEntry!.remove();
      _overlayEntry = null;
    }
    _overlayTimer?.cancel();
  }

  Color _getEventCategoryColor(String category) {
    switch (category.toLowerCase()) {
      case 'workshop':
        return Colors.blue;
      case 'fitness':
        return Colors.green;
      case 'cooking':
        return Colors.orange;
      case 'wellness':
        return Colors.purple;
      case 'social':
        return Colors.pink;
      case 'learning':
        return Colors.indigo;
      default:
        return const Color.fromARGB(255, 233, 96, 17);
    }
  }

  IconData _getChallengeIconData(String iconName) {
    switch (iconName) {
      case 'restaurant':
        return Icons.restaurant;
      case 'fitness_center':
        return Icons.fitness_center;
      case 'local_drink':
        return Icons.local_drink;
      case 'nightlight_round':
        return Icons.nightlight_round;
      case 'emoji_events':
        return Icons.emoji_events;
      case 'directions_run':
        return Icons.directions_run;
      case 'water_drop':
        return Icons.water_drop;
      case 'bedtime':
        return Icons.bedtime;
      default:
        return Icons.help;
    }
  }

  Color? _parseChallengeColor(dynamic colorData) {
    if (colorData == null) return null;
    if (colorData is String) {
      try {
        return Color(int.parse(colorData.replaceFirst('#', '0xFF')));
      } catch (e) {
        return null;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    // Initialize scaling utils with current context
    ScalingUtils.initializeWithContext(context);

    if (_currentUser == null) {
      return _buildNotSignedInView();
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: EdgeInsets.only(
              top: ScalingUtils.getResponsiveDimension(14.0),
              left: ScalingUtils.getResponsiveDimension(24.0),
              right: ScalingUtils.getResponsiveDimension(24.0),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Text(
                  "Community Hub",
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(33.0),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                SizedBox(height: ScalingUtils.getResponsiveDimension(4.0)),
                Text(
                  "Connect with others",
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(15.0),
                    color: const Color.fromARGB(255, 64, 63, 63),
                    fontWeight: FontWeight.w400,
                  ),
                ),
                SizedBox(height: ScalingUtils.getResponsiveDimension(10.0)),

                // Your Friends Section
                StreamBuilder<QuerySnapshot>(
                  stream: _communityService.getUserFriends(_currentUser.uid),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return _buildErrorContainer('Error loading friends');
                    }

                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return _buildFriendsLoading();
                    }

                    final friends = snapshot.data?.docs ?? [];
                    return Container(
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
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: EdgeInsets.only(
                              left: ScalingUtils.getResponsiveDimension(16.0),
                              top: ScalingUtils.getResponsiveDimension(16.0),
                            ),
                            child: Text(
                              "Your friends",
                              style: GoogleFonts.poppins(
                                fontSize: ScalingUtils.getResponsiveFontSize(
                                  18.0,
                                ),
                                fontWeight: FontWeight.w500,
                                color: const Color.fromARGB(255, 0, 0, 0),
                              ),
                            ),
                          ),
                          _buildFriendsListContainer(context, friends),
                        ],
                      ),
                    );
                  },
                ),
                SizedBox(height: ScalingUtils.getResponsiveDimension(16.0)),

                // Create Post Button
                _buildCreatePostButton(context),
                SizedBox(height: ScalingUtils.getResponsiveDimension(16.0)),

                // Community Navigation Boxes
                _buildNavigationBoxes(context),
                SizedBox(height: ScalingUtils.getResponsiveDimension(24.0)),

                // Friend Activity Section
                StreamBuilder<QuerySnapshot>(
                  stream: _communityService.getFriendActivitiesSimple(
                    _currentUser.uid,
                  ),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return _buildErrorContainer('Error loading activities');
                    }

                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return _buildActivitiesLoading();
                    }

                    final activities = snapshot.data?.docs ?? [];
                    return Container(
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
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: EdgeInsets.only(
                              left: ScalingUtils.getResponsiveDimension(16.0),
                              top: ScalingUtils.getResponsiveDimension(16.0),
                              bottom: ScalingUtils.getResponsiveDimension(1.0),
                            ),
                            child: Text(
                              "Friend Activity",
                              style: GoogleFonts.poppins(
                                fontSize: ScalingUtils.getResponsiveFontSize(
                                  18.0,
                                ),
                                fontWeight: FontWeight.w500,
                                color: const Color.fromARGB(255, 0, 0, 0),
                              ),
                            ),
                          ),
                          _buildFriendNotifications(context, activities),
                        ],
                      ),
                    );
                  },
                ),
                SizedBox(height: ScalingUtils.getResponsiveDimension(24.0)),

                // Directory Section (static content)
                _buildDirectorySection(context),
                SizedBox(height: ScalingUtils.getResponsiveDimension(24.0)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNotSignedInView() {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.people_outline,
              size: ScalingUtils.getResponsiveDimension(64.0),
              color: Colors.grey,
            ),
            SizedBox(height: ScalingUtils.getResponsiveDimension(16.0)),
            Text(
              'Sign in to access Community',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(18.0),
              ),
            ),
            SizedBox(height: ScalingUtils.getResponsiveDimension(8.0)),
            Text(
              'Connect with friends and share your journey',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(14.0),
                color: Colors.grey,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCreatePostButton(BuildContext context) {
    return Container(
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
      padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16.0)),
      child: ElevatedButton(
        onPressed: () => _showCreatePostBottomSheet(context),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color.fromARGB(255, 233, 96, 17),
          padding: EdgeInsets.symmetric(
            vertical: ScalingUtils.getResponsiveDimension(12.0),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              ScalingUtils.getResponsiveDimension(12.0),
            ),
          ),
          elevation: 0,
        ),
        child: Text(
          'Create a Post',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(16.0),
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  void _showCreatePostBottomSheet(BuildContext context) {
    _postController.clear();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
          ),
          child: Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: EdgeInsets.fromLTRB(
              ScalingUtils.getResponsiveDimension(20.0),
              ScalingUtils.getResponsiveDimension(8.0),
              ScalingUtils.getResponsiveDimension(20.0),
              ScalingUtils.getResponsiveDimension(20.0),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Handle bar
                Center(
                  child: Container(
                    width: ScalingUtils.getResponsiveDimension(40.0),
                    height: ScalingUtils.getResponsiveDimension(4.0),
                    margin: EdgeInsets.only(
                      bottom: ScalingUtils.getResponsiveDimension(16.0),
                    ),
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),

                // Header row
                Row(
                  children: [
                    _currentUserPhotoBase64.isNotEmpty
                        ? ClipOval(
                            child: Image.memory(
                              base64Decode(_currentUserPhotoBase64),
                              width: ScalingUtils.getResponsiveDimension(40.0),
                              height: ScalingUtils.getResponsiveDimension(40.0),
                              fit: BoxFit.cover,
                            ),
                          )
                        : Container(
                            width: ScalingUtils.getResponsiveDimension(40.0),
                            height: ScalingUtils.getResponsiveDimension(40.0),
                            decoration: BoxDecoration(
                              color: const Color.fromARGB(
                                255,
                                233,
                                96,
                                17,
                              ).withValues(alpha: 0.1),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.person,
                              color: Color.fromARGB(255, 233, 96, 17),
                            ),
                          ),
                    SizedBox(width: ScalingUtils.getResponsiveDimension(12.0)),
                    Text(
                      'Create a Post',
                      style: GoogleFonts.poppins(
                        fontSize: ScalingUtils.getResponsiveFontSize(16.0),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      icon: const Icon(Icons.close),
                      iconSize: ScalingUtils.getResponsiveDimension(22.0),
                      color: Colors.grey[600],
                    ),
                  ],
                ),

                SizedBox(height: ScalingUtils.getResponsiveDimension(14.0)),

                // Text field
                TextField(
                  controller: _postController,
                  maxLines: 4,
                  minLines: 2,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: "Share something with your friends...",
                    hintStyle: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(13.0),
                      color: Colors.grey[400],
                    ),
                    border: InputBorder.none,
                  ),
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(14.0),
                  ),
                ),

                SizedBox(height: ScalingUtils.getResponsiveDimension(12.0)),
                Divider(color: Colors.grey[200]),
                SizedBox(height: ScalingUtils.getResponsiveDimension(8.0)),

                // Post button row
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    ElevatedButton(
                      onPressed: () async {
                        final text = _postController.text.trim();
                        if (text.isEmpty) {
                          ScaffoldMessenger.of(sheetContext).showSnackBar(
                            const SnackBar(
                              content: Text('Write something to post'),
                            ),
                          );
                          return;
                        }
                        try {
                          final userName = await UserService.getDisplayName(
                            _currentUser!.uid,
                          );
                          await _communityService.createPost(
                            _currentUser.uid,
                            text,
                            userName ?? 'User',
                          );
                          _postController.clear();
                          Navigator.pop(sheetContext);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Post shared with friends!'),
                            ),
                          );
                        } catch (e) {
                          ScaffoldMessenger.of(
                            sheetContext,
                          ).showSnackBar(SnackBar(content: Text('Error: $e')));
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color.fromARGB(255, 233, 96, 17),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            ScalingUtils.getResponsiveDimension(20.0),
                          ),
                        ),
                        padding: EdgeInsets.symmetric(
                          horizontal: ScalingUtils.getResponsiveDimension(24.0),
                          vertical: ScalingUtils.getResponsiveDimension(10.0),
                        ),
                        elevation: 0,
                      ),
                      child: Text(
                        'Post',
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(14.0),
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildFriendsListContainer(
    BuildContext context,
    List<DocumentSnapshot> friends,
  ) {
    return Container(
      height: ScalingUtils.getResponsiveDimension(155.0),
      padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16.0)),
      child: Row(
        children: [
          Expanded(
            child: friends.isEmpty
                ? _buildAddFriendsIllustration()
                : ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: friends.length,
                    itemBuilder: (context, index) {
                      final friend =
                          friends[index].data() as Map<String, dynamic>;
                      return Padding(
                        padding: EdgeInsets.only(
                          left: index == 0
                              ? 0
                              : ScalingUtils.getResponsiveDimension(6.0),
                          right: index == friends.length - 1
                              ? 0
                              : ScalingUtils.getResponsiveDimension(6.0),
                        ),
                        child: _buildFriendBox(
                          context,
                          friend,
                          friends[index].id,
                        ),
                      );
                    },
                  ),
          ),
          SizedBox(width: ScalingUtils.getResponsiveDimension(6.0)),
          _buildAddFriendButton(),
        ],
      ),
    );
  }

  Widget _buildAddFriendsIllustration() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.link,
          size: ScalingUtils.getResponsiveDimension(18.0),
          color: Colors.grey[300],
        ),
        SizedBox(height: ScalingUtils.getResponsiveDimension(4.0)),
        Text(
          'No friends yet!',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(12.0),
            fontWeight: FontWeight.w500,
            color: Colors.grey[500],
          ),
        ),
        Text(
          'Share your invite link to get started.',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(10.0),
            color: Colors.grey[400],
          ),
        ),
      ],
    );
  }

  Widget _buildAddFriendButton() {
    return Container(
      width: ScalingUtils.getResponsiveDimension(36.0),
      height: ScalingUtils.getResponsiveDimension(145.0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(11.0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.2),
            spreadRadius: 1,
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ElevatedButton(
        onPressed: _showAddFriendDialog,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color.fromARGB(255, 233, 96, 17),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              ScalingUtils.getResponsiveDimension(11.0),
            ),
          ),
          padding: EdgeInsets.zero,
          elevation: 0,
        ),
        child: Icon(
          Icons.person_add,
          color: Colors.white,
          size: ScalingUtils.getResponsiveDimension(20.0),
        ),
      ),
    );
  }

  void _showAddFriendDialog() async {
    try {
      final userData = await _communityService.getUserFriendCode();
      final friendCode = userData['friendCode'] ?? '';
      final parentContext = context;

      // Create a focus node for the text field
      final focusNode = FocusNode();

      showDialog(
        context: context,
        barrierDismissible: true,
        builder: (context) {
          return PopScope(
            canPop: true,
            onPopInvoked: (didPop) {
              if (didPop) {
                focusNode.dispose();
              }
            },
            child: AlertDialog(
              title: Text(
                'Add a Friend',
                style: TextStyle(
                  fontSize: ScalingUtils.getResponsiveFontSize(16.0),
                ),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Your Friend Code:'),
                  SizedBox(height: ScalingUtils.getResponsiveDimension(10.0)),
                  Container(
                    padding: EdgeInsets.all(
                      ScalingUtils.getResponsiveDimension(8.0),
                    ),
                    decoration: BoxDecoration(
                      color: Colors.grey[100],
                      borderRadius: BorderRadius.circular(
                        ScalingUtils.getResponsiveDimension(8.0),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: SelectableText(
                            friendCode,
                            style: TextStyle(
                              fontSize: ScalingUtils.getResponsiveFontSize(
                                16.0,
                              ),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: Icon(
                            Icons.copy,
                            size: ScalingUtils.getResponsiveDimension(18.0),
                          ),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: friendCode));
                            ScaffoldMessenger.of(parentContext).showSnackBar(
                              const SnackBar(content: Text('Code copied!')),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: ScalingUtils.getResponsiveDimension(15.0)),
                  const Divider(),
                  SizedBox(height: ScalingUtils.getResponsiveDimension(15.0)),
                  const Text('Enter Friend\'s Code:'),
                  SizedBox(height: ScalingUtils.getResponsiveDimension(10.0)),
                  TextField(
                    controller: _friendCodeController,
                    focusNode: focusNode,
                    decoration: InputDecoration(
                      hintText: 'Enter 6-digit code',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(
                          ScalingUtils.getResponsiveDimension(8.0),
                        ),
                      ),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: ScalingUtils.getResponsiveDimension(12.0),
                        vertical: ScalingUtils.getResponsiveDimension(8.0),
                      ),
                    ),
                    textCapitalization: TextCapitalization.characters,
                    maxLength: 6,
                    buildCounter:
                        (
                          context, {
                          required currentLength,
                          required isFocused,
                          maxLength,
                        }) => null,
                  ),
                  SizedBox(height: ScalingUtils.getResponsiveDimension(10.0)),
                  Text(
                    'Share your code with friends or enter their code to connect instantly!',
                    style: TextStyle(
                      fontSize: ScalingUtils.getResponsiveFontSize(12.0),
                      color: Colors.grey,
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    focusNode.dispose();
                    Navigator.pop(context);
                  },
                  child: Text(
                    'Cancel',
                    style: TextStyle(
                      fontSize: ScalingUtils.getResponsiveFontSize(14.0),
                    ),
                  ),
                ),
                ElevatedButton(
                  onPressed: () async {
                    FocusScope.of(context).unfocus();

                    final codeToAdd = _friendCodeController.text.trim();
                    if (codeToAdd.isEmpty) {
                      ScaffoldMessenger.of(parentContext).showSnackBar(
                        const SnackBar(
                          content: Text('Please enter a friend code'),
                        ),
                      );
                      return;
                    }

                    if (codeToAdd == friendCode) {
                      ScaffoldMessenger.of(parentContext).showSnackBar(
                        const SnackBar(content: Text('Cannot add yourself')),
                      );
                      return;
                    }

                    try {
                      await _communityService.addFriendByCode(codeToAdd);
                      ScaffoldMessenger.of(parentContext).showSnackBar(
                        const SnackBar(
                          content: Text('Friend added successfully!'),
                        ),
                      );
                      focusNode.dispose();
                      Navigator.pop(context);
                    } catch (e) {
                      ScaffoldMessenger.of(parentContext).showSnackBar(
                        SnackBar(content: Text('Error adding friend: $e')),
                      );
                    }
                  },
                  child: Text(
                    'Add Friend',
                    style: TextStyle(
                      fontSize: ScalingUtils.getResponsiveFontSize(14.0),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ).then((_) {
        // Clean up focus node when dialog closes
        focusNode.dispose();
        FocusScope.of(context).unfocus();
      });
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  Widget _buildFriendBox(
    BuildContext context,
    Map<String, dynamic> friend,
    String friendDocId,
  ) {
    // Use friend['userId'] instead of friendDocId for user status
    final friendUserId = friend['userId'] ?? friendDocId;

    // Initialize animation controller if not exists
    if (!_animationControllers.containsKey(friendUserId)) {
      _animationControllers[friendUserId] = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 200),
      );
      _isTapped[friendUserId] = false;
    }

    final animationController = _animationControllers[friendUserId]!;
    final scaleAnimation = Tween<double>(begin: 1.0, end: 0.95).animate(
      CurvedAnimation(parent: animationController, curve: Curves.easeOut),
    );

    // Stream for real-time user status - FIXED: Use friendUserId
    return StreamBuilder<DocumentSnapshot>(
      stream: _communityService.getUserStatusStream(friendUserId),
      builder: (context, snapshot) {
        final userData = snapshot.data?.data() as Map<String, dynamic>? ?? {};
        final lastActive = userData['lastActive'] as Timestamp?;
        final String friendPhotoBase64 =
            userData['photoBase64'] as String? ?? '';
        final String rawUsername = friend['username'] as String? ?? '';
        final String friendInitials = rawUsername.isNotEmpty
            ? rawUsername
                  .trim()
                  .split(' ')
                  .where((w) => w.isNotEmpty)
                  .map((w) => w[0].toUpperCase())
                  .take(2)
                  .join()
            : '?';
        final isOnline = _isUserOnline(lastActive); // Use local method
        final statusText = _getStatusText(
          lastActive,
          isOnline,
        ); // Use local method

        return GestureDetector(
          onTapDown: (details) {
            _isTapped[friendUserId] = true;
            animationController.forward();
            _showFriendOptionsOverlay(
              context,
              details.globalPosition,
              friend,
              friendUserId,
            );
          },
          onTapUp: (details) {
            if (_isTapped[friendUserId] == true) {
              animationController.reverse();
              _isTapped[friendUserId] = false;
            }
          },
          onTapCancel: () {
            if (_isTapped[friendUserId] == true) {
              animationController.reverse();
              _isTapped[friendUserId] = false;
            }
          },
          child: AnimatedBuilder(
            animation: animationController,
            builder: (context, child) {
              return Transform.scale(
                scale: scaleAnimation.value,
                child: Container(
                  key: Key(friendUserId),
                  width: ScalingUtils.getResponsiveDimension(140.0),
                  decoration: BoxDecoration(
                    color: Colors.grey[50],
                    borderRadius: BorderRadius.circular(
                      ScalingUtils.getResponsiveDimension(12.0),
                    ),
                    border: Border.all(color: Colors.grey.shade200),
                    boxShadow: [
                      if (animationController.value > 0)
                        BoxShadow(
                          color: Colors.black.withOpacity(
                            0.1 * animationController.value,
                          ),
                          blurRadius: 8 * animationController.value,
                          spreadRadius: 1 * animationController.value,
                        ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header row: avatar + name/subheading + member badge
                      Padding(
                        padding: EdgeInsets.all(
                          ScalingUtils.getResponsiveDimension(8.0),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            // Avatar
                            friendPhotoBase64.isNotEmpty
                                ? ClipOval(
                                    child: Image.memory(
                                      base64Decode(friendPhotoBase64),
                                      width:
                                          ScalingUtils.getResponsiveDimension(
                                            36.0,
                                          ),
                                      height:
                                          ScalingUtils.getResponsiveDimension(
                                            36.0,
                                          ),
                                      fit: BoxFit.cover,
                                    ),
                                  )
                                : Container(
                                    width: ScalingUtils.getResponsiveDimension(
                                      36.0,
                                    ),
                                    height: ScalingUtils.getResponsiveDimension(
                                      36.0,
                                    ),
                                    decoration: const BoxDecoration(
                                      color: Color.fromARGB(255, 233, 96, 17),
                                      shape: BoxShape.circle,
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      friendInitials,
                                      style: GoogleFonts.poppins(
                                        fontSize:
                                            ScalingUtils.getResponsiveFontSize(
                                              13.0,
                                            ),
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                            SizedBox(
                              width: ScalingUtils.getResponsiveDimension(8.0),
                            ),
                            // Name + subheading
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    friend['username'] ?? 'Friend',
                                    style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.w600,
                                      fontSize:
                                          ScalingUtils.getResponsiveFontSize(
                                            12.0,
                                          ),
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    friend['title'] ?? 'Community Member',
                                    style: GoogleFonts.poppins(
                                      fontSize:
                                          ScalingUtils.getResponsiveFontSize(
                                            10.0,
                                          ),
                                      color: Colors.grey,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            if (friend['isMember'] ?? false)
                              Padding(
                                padding: EdgeInsets.only(
                                  left: ScalingUtils.getResponsiveDimension(
                                    4.0,
                                  ),
                                ),
                                child: Icon(
                                  Icons.star,
                                  color: Colors.amber,
                                  size: ScalingUtils.getResponsiveDimension(
                                    16.0,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),

                      const Spacer(),

                      // Status section - everything inside the container
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.all(
                          ScalingUtils.getResponsiveDimension(8.0),
                        ),
                        decoration: BoxDecoration(
                          color: isOnline
                              ? Colors.green.shade50
                              : Colors.grey[200],
                          borderRadius: BorderRadius.only(
                            bottomLeft: Radius.circular(
                              ScalingUtils.getResponsiveDimension(12.0),
                            ),
                            bottomRight: Radius.circular(
                              ScalingUtils.getResponsiveDimension(12.0),
                            ),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                statusText,
                                style: GoogleFonts.poppins(
                                  fontSize: ScalingUtils.getResponsiveFontSize(
                                    10.0,
                                  ),
                                  color: isOnline
                                      ? Colors.green.shade800
                                      : Colors.grey[700],
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            SizedBox(
                              width: ScalingUtils.getResponsiveDimension(4.0),
                            ),
                            Container(
                              width: ScalingUtils.getResponsiveDimension(12.0),
                              height: ScalingUtils.getResponsiveDimension(12.0),
                              decoration: BoxDecoration(
                                color: isOnline ? Colors.green : Colors.grey,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: ScalingUtils.getResponsiveDimension(
                                    2.0,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Future<void> debugFriendActivities(String userId) async {
    try {
      final now = DateTime.now();
      final oneDayAgo = now.subtract(Duration(days: 1));

      // Use a local reference to the activities collection instead of an undefined member
      final activitiesCollection = FirebaseFirestore.instance.collection(
        'activities',
      );

      final activitiesQuery = await activitiesCollection
          .where('targetUserId', isEqualTo: userId)
          .where('timestamp', isGreaterThan: Timestamp.fromDate(oneDayAgo))
          .orderBy('timestamp', descending: true)
          .limit(10)
          .get();

      print(
        '🔍 DEBUG FRIEND ACTIVITIES: Found ${activitiesQuery.docs.length} activities for user $userId',
      );

      for (final doc in activitiesQuery.docs) {
        final data = doc.data();
        print('📋 Activity ID: ${doc.id}');
        print('   - type: ${data['type']}');
        print('   - username: ${data['username']}');
        print('   - content: ${data['content']}');
        print('   - mealImageUrl: ${data['mealImageUrl']}');
        print('   - mealType: ${data['mealType']}');
        print('   - has mealImageUrl: ${data['mealImageUrl'] != null}');
        print(
          '   - mealImageUrl is valid URL: ${data['mealImageUrl']?.startsWith('http') ?? false}',
        );
        print('   ---');
      }
    } catch (e) {
      print('❌ Friend activities debug error: $e');
    }
  }

  void _showFriendOptionsOverlay(
    BuildContext context,
    Offset position,
    Map<String, dynamic> friend,
    String friendDocId,
  ) {
    final actualFriendUserId = friend['userId'] ?? friendDocId;

    _removeOverlay(); // Remove any existing overlay
    final overlayState = Overlay.of(context);

    // Calculate position to ensure overlay stays within screen bounds
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;

    double left = position.dx - ScalingUtils.getResponsiveDimension(60.0);
    double top = position.dy - -ScalingUtils.getResponsiveDimension(40.0);

    // Ensure overlay stays within screen bounds
    if (left < 10) left = 10;
    if (left + ScalingUtils.getResponsiveDimension(160.0) > screenWidth) {
      left = screenWidth - ScalingUtils.getResponsiveDimension(170.0);
    }
    if (top < 10) top = 10;
    if (top + ScalingUtils.getResponsiveDimension(200.0) > screenHeight) {
      top = screenHeight - ScalingUtils.getResponsiveDimension(210.0);
    }

    _overlayEntry = OverlayEntry(
      builder: (context) => Stack(
        children: [
          // This transparent gesture detector covers the entire screen
          // and closes the overlay when tapped
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: _removeOverlayWithAnimation,
            child: Container(
              color: Colors.transparent,
              width: double.infinity,
              height: double.infinity,
            ),
          ),
          // Your existing overlay content
          AnimatedPositioned(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
            left: left,
            top: top,
            child: ScaleTransition(
              scale: CurvedAnimation(
                parent: AnimationController(
                  vsync: overlayState,
                  duration: const Duration(milliseconds: 300),
                )..forward(),
                curve: Curves.easeOutBack,
              ),
              child: Material(
                color: Colors.transparent,
                child: Container(
                  width: ScalingUtils.getResponsiveDimension(160.0),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(
                      ScalingUtils.getResponsiveDimension(16.0),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.2),
                        blurRadius: 10,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Profile preview header
                      Container(
                        padding: EdgeInsets.all(
                          ScalingUtils.getResponsiveDimension(12.0),
                        ),
                        decoration: BoxDecoration(
                          color: Colors.grey[100],
                          borderRadius: BorderRadius.only(
                            topLeft: Radius.circular(
                              ScalingUtils.getResponsiveDimension(16.0),
                            ),
                            topRight: Radius.circular(
                              ScalingUtils.getResponsiveDimension(16.0),
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.person,
                              size: ScalingUtils.getResponsiveDimension(16.0),
                              color: Colors.grey,
                            ),
                            SizedBox(
                              width: ScalingUtils.getResponsiveDimension(8.0),
                            ),
                            Expanded(
                              child: Text(
                                friend['username'] ?? 'Friend',
                                style: GoogleFonts.poppins(
                                  fontSize: ScalingUtils.getResponsiveFontSize(
                                    12.0,
                                  ),
                                  fontWeight: FontWeight.w600,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Options list
                      _buildOptionItem(
                        icon: Icons.person,
                        title: 'View Profile',
                        onTap: () {
                          _removeOverlayWithAnimation();
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => ProfileView(
                                userId: friendDocId,
                                username: friend['username'] ?? 'Friend',
                              ),
                            ),
                          );
                        },
                      ),
                      _buildOptionItem(
                        icon: Icons.notifications,
                        title: 'Remind to Eat',
                        onTap: () {
                          _removeOverlayWithAnimation();
                          _communityService.sendReminder(
                            _currentUser!.uid,
                            actualFriendUserId,
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Reminder sent to ${friend['username']}',
                              ),
                            ),
                          );
                        },
                      ),
                      _buildOptionItem(
                        icon: Icons.delete,
                        title: 'Remove Friend',
                        onTap: () {
                          _removeOverlayWithAnimation();
                          _showDeleteConfirmation(context, friend, friendDocId);
                        },
                        isDestructive: true,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    overlayState.insert(_overlayEntry!);

    // Auto-remove overlay after 5 seconds if not interacted with
    _overlayTimer = Timer(const Duration(seconds: 5), () {
      _removeOverlayWithAnimation();
    });
  }

  void _showDeleteConfirmation(
    BuildContext context,
    Map<String, dynamic> friend,
    String friendDocId,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Remove Friend',
          style: TextStyle(fontSize: ScalingUtils.getResponsiveFontSize(16.0)),
        ),
        content: Text(
          'Are you sure you want to remove ${friend['username']} from your friends?',
          style: TextStyle(fontSize: ScalingUtils.getResponsiveFontSize(14.0)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Cancel',
              style: TextStyle(
                fontSize: ScalingUtils.getResponsiveFontSize(14.0),
              ),
            ),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              try {
                await _communityService.removeFriend(friendDocId);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Removed ${friend['username']} from friends'),
                  ),
                );
                // Refresh the UI by calling setState
                setState(() {});
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Error removing friend: $e')),
                );
              }
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text(
              'Remove',
              style: TextStyle(
                fontSize: ScalingUtils.getResponsiveFontSize(14.0),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _removeOverlayWithAnimation() {
    if (_overlayEntry != null) {
      final overlay = _overlayEntry!;

      // Create fade out animation
      final controller = AnimationController(
        duration: const Duration(milliseconds: 200),
        vsync: this,
      );

      controller.addListener(() {
        overlay.markNeedsBuild();
      });

      controller.addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          overlay.remove();
          _overlayEntry = null;
          controller.dispose();
        }
      });

      controller.forward();
    }
    _overlayTimer?.cancel();
  }

  Widget _buildOptionItem({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    bool isDestructive = false,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onHover: (hovering) {},
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(8.0),
        ),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: ScalingUtils.getResponsiveDimension(12.0),
            vertical: ScalingUtils.getResponsiveDimension(10.0),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: ScalingUtils.getResponsiveDimension(18.0),
                color: isDestructive ? Colors.red : Colors.grey[700],
              ),
              SizedBox(width: ScalingUtils.getResponsiveDimension(8.0)),
              Text(
                title,
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(12.0),
                  color: isDestructive ? Colors.red : Colors.grey[700],
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFriendNotifications(
    BuildContext context,
    List<DocumentSnapshot> activities,
  ) {
    // Filter to last 24 hours
    final validActivities = activities.where((activity) {
      final activityData = activity.data() as Map<String, dynamic>? ?? {};
      final timestamp = activityData['timestamp'] as Timestamp?;
      if (timestamp == null) return true;
      return DateTime.now().difference(timestamp.toDate()).inHours <= 24;
    }).toList();

    return Container(
      height: ScalingUtils.getResponsiveDimension(200.0),
      padding: EdgeInsets.only(top: ScalingUtils.getResponsiveDimension(6.0)),
      child: activities.isEmpty
          ? _buildNoActivitiesPlaceholder()
          : ListView.builder(
              physics: const ClampingScrollPhysics(),
              itemCount: validActivities.length,
              itemBuilder: (context, index) {
                final doc = validActivities[index];
                final activity = doc.data() as Map<String, dynamic>;
                return _buildActivityItem(doc.id, activity);
              },
            ),
    );
  }

  Widget _buildActivityItem(String docId, Map<String, dynamic> activity) {
    final type = activity['type'] ?? '';
    final username = activity['username'] ?? 'A friend';
    final timestamp = activity['timestamp'] as Timestamp?;
    final timeAgo = timestamp != null
        ? _getTimeAgo(timestamp.toDate())
        : 'Recently';
    final likes = Map<String, dynamic>.from(activity['likes'] ?? {});
    final isLiked = _currentUser != null && likes.containsKey(_currentUser.uid);
    final likeCount = likes.length;
    final reactions = Map<String, dynamic>.from(activity['reactions'] ?? {});
    final mealImageUrl = activity['mealImageUrl'] as String?;

    IconData icon;
    String title;
    String subtitle;
    Color iconColor = const Color.fromARGB(255, 233, 96, 17);

    switch (type) {
      case 'order_placed':
        icon = Icons.shopping_bag_outlined;
        final streak = activity['orderStreak'] as int? ?? 0;
        final restaurant = activity['restaurantName'] ?? 'a restaurant';
        title = '$username placed an order';
        subtitle =
            'From $restaurant${streak > 1 ? " · 🔥 $streak-order streak" : ""}';
        iconColor = Colors.deepOrange;
        break;
      case 'order_streak':
        icon = Icons.local_fire_department;
        title = '🔥 Streak milestone!';
        subtitle = activity['content'] ?? '';
        iconColor = Colors.orange;
        break;
      case 'challenge_completed':
        icon = Icons.emoji_events_outlined;
        title = '$username completed a challenge!';
        subtitle = activity['challengeName'] ?? 'Great achievement!';
        iconColor = Colors.amber[700]!;
        break;
      case 'reminder':
        icon = Icons.notifications_active_outlined;
        title = '$username sent you a reminder';
        subtitle = 'Time to log your meal!';
        iconColor = Colors.blue;
        break;
      case 'friend_add':
        icon = Icons.person_add_outlined;
        title = '$username joined your friends!';
        subtitle = 'Say hello 👋';
        iconColor = Colors.green;
        break;
      case 'post':
      case 'meal_post':
        icon = Icons.article_outlined;
        title = 'Post from $username';
        subtitle = activity['content'] ?? '';
        iconColor = const Color.fromARGB(255, 233, 96, 17);
        break;
      default:
        icon = Icons.notifications_none;
        title = 'Activity from $username';
        subtitle = activity['content'] ?? '';
    }

    return Container(
      margin: EdgeInsets.symmetric(
        horizontal: ScalingUtils.getResponsiveDimension(16.0),
        vertical: ScalingUtils.getResponsiveDimension(4.0),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: ScalingUtils.getResponsiveDimension(12.0),
        vertical: ScalingUtils.getResponsiveDimension(10.0),
      ),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(12.0),
        ),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          // Icon circle or image thumbnail for post types
          (type == 'post' || type == 'meal_post') &&
                  mealImageUrl != null &&
                  mealImageUrl.startsWith('http')
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(
                    ScalingUtils.getResponsiveDimension(8.0),
                  ),
                  child: Image.network(
                    mealImageUrl,
                    width: ScalingUtils.getResponsiveDimension(36.0),
                    height: ScalingUtils.getResponsiveDimension(36.0),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      width: ScalingUtils.getResponsiveDimension(36.0),
                      height: ScalingUtils.getResponsiveDimension(36.0),
                      decoration: BoxDecoration(
                        color: iconColor.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Icon(
                          icon,
                          color: iconColor,
                          size: ScalingUtils.getResponsiveDimension(18.0),
                        ),
                      ),
                    ),
                  ),
                )
              : Container(
                  width: ScalingUtils.getResponsiveDimension(36.0),
                  height: ScalingUtils.getResponsiveDimension(36.0),
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Icon(
                      icon,
                      color: iconColor,
                      size: ScalingUtils.getResponsiveDimension(18.0),
                    ),
                  ),
                ),
          SizedBox(width: ScalingUtils.getResponsiveDimension(10.0)),

          // Text
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(12.0),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(10.0),
                      color: Colors.grey[600],
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                Text(
                  timeAgo,
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(9.0),
                    color: Colors.grey[400],
                  ),
                ),
              ],
            ),
          ),

          // Reactions + like
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Emoji reaction button
              GestureDetector(
                onTap: () => _showReactionPicker(docId, activity),
                child: Container(
                  padding: EdgeInsets.all(
                    ScalingUtils.getResponsiveDimension(4.0),
                  ),
                  child: Text(
                    reactions.values.isNotEmpty
                        ? reactions.values.last.toString()
                        : '😊',
                    style: TextStyle(
                      fontSize: ScalingUtils.getResponsiveFontSize(16.0),
                    ),
                  ),
                ),
              ),
              // Like button
              GestureDetector(
                onTap: () async {
                  if (_currentUser == null) return;
                  await _communityService.likeActivity(docId, _currentUser.uid);
                },
                child: Row(
                  children: [
                    Icon(
                      isLiked ? Icons.favorite : Icons.favorite_border,
                      color: isLiked ? Colors.red : Colors.grey[400],
                      size: ScalingUtils.getResponsiveDimension(16.0),
                    ),
                    if (likeCount > 0) ...[
                      SizedBox(width: ScalingUtils.getResponsiveDimension(2.0)),
                      Text(
                        '$likeCount',
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(9.0),
                          color: Colors.grey[500],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showReactionPicker(String docId, Map<String, dynamic> activity) {
    final emojis = ['❤️', '😂', '🔥', '👏', '😍', '💪', '🙌', '😮'];
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(20.0)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'React',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(14.0),
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(height: ScalingUtils.getResponsiveDimension(16.0)),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: emojis.map((emoji) {
                return GestureDetector(
                  onTap: () async {
                    Navigator.pop(ctx);
                    if (_currentUser != null) {
                      final targetUserId = activity['userId'] as String?;
                      await _communityService.reactToActivity(
                        _currentUser.uid,
                        docId,
                        emoji,
                        targetUserId,
                      );
                    }
                  },
                  child: Text(
                    emoji,
                    style: TextStyle(
                      fontSize: ScalingUtils.getResponsiveFontSize(28.0),
                    ),
                  ),
                );
              }).toList(),
            ),
            SizedBox(height: ScalingUtils.getResponsiveDimension(8.0)),
          ],
        ),
      ),
    );
  }

  // Default meal image placeholder

  Widget _buildNoActivitiesPlaceholder() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.notifications_none,
            size: ScalingUtils.getResponsiveDimension(48.0),
            color: Colors.grey[300],
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(8.0)),
          Text(
            'No recent activity',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(14.0),
              color: Colors.grey[500],
            ),
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(4.0)),
          Text(
            'Your friends\' activities will appear here',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(12.0),
              color: Colors.grey[400],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavigationBoxes(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('events')
          .where(
            'date',
            isGreaterThanOrEqualTo: Timestamp.fromDate(DateTime.now()),
          )
          .orderBy('date')
          .limit(3)
          .snapshots(),
      builder: (context, eventsSnapshot) {
        if (eventsSnapshot.connectionState == ConnectionState.waiting) {
          return _buildLoadingOscillationWindows();
        }

        final events = eventsSnapshot.data?.docs ?? [];

        return StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('challenges')
              .where(
                'endDate',
                isGreaterThanOrEqualTo: Timestamp.fromDate(DateTime.now()),
              )
              .orderBy('endDate')
              .limit(3)
              .snapshots(),
          builder: (context, challengesSnapshot) {
            if (challengesSnapshot.connectionState == ConnectionState.waiting) {
              return _buildLoadingOscillationWindows();
            }

            final challenges = challengesSnapshot.data?.docs ?? [];

            if (events.isEmpty && challenges.isEmpty) {
              return _buildStaticNavigationBoxes(context);
            }

            return _buildOscillationWindows(context, events, challenges);
          },
        );
      },
    );
  }

  Widget _buildOscillationWindows(
    BuildContext context,
    List<DocumentSnapshot> events,
    List<DocumentSnapshot> challenges,
  ) {
    // Start timers for auto-rotation if we have data
    if (events.isNotEmpty && _eventsWindowTimer == null) {
      _eventsWindowTimer = Timer.periodic(const Duration(seconds: 6), (timer) {
        if (mounted && _eventPageController.hasClients) {
          final current =
              _eventPageController.page?.round() ?? _currentEventWindowIndex;
          final next = (current + 1) % events.length;
          _eventPageController.animateToPage(
            next,
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeInOut,
          );
        }
      });
    }

    if (challenges.isNotEmpty && _challengesWindowTimer == null) {
      _challengesWindowTimer = Timer.periodic(const Duration(seconds: 7), (
        timer,
      ) {
        if (mounted && _challengePageController.hasClients) {
          final current =
              _challengePageController.page?.round() ??
              _currentChallengeWindowIndex;
          final next = (current + 1) % challenges.length;
          _challengePageController.animateToPage(
            next,
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeInOut,
          );
        }
      });
    }

    return Column(
      children: [
        // Events Window
        _buildEventWindow(context, events, _currentEventWindowIndex),
        SizedBox(height: ScalingUtils.getResponsiveDimension(12.0)),

        // Challenges Window
        _buildChallengeWindow(
          context,
          challenges,
          _currentChallengeWindowIndex,
        ),
      ],
    );
  }

  Widget _buildEventWindow(
    BuildContext context,
    List<DocumentSnapshot> events,
    int currentIndex,
  ) {
    if (events.isEmpty) {
      return _buildStaticNavigationBox(
        context: context,
        title: 'Events',
        subtitle: 'Join community events',
        icon: Icons.event_outlined,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const EventsPage()),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(
        ScalingUtils.getResponsiveDimension(20.0),
      ),
      child: SizedBox(
        height: ScalingUtils.getResponsiveDimension(60.0),
        child: PageView.builder(
          controller: _eventPageController,
          onPageChanged: (index) {
            setState(() {
              _currentEventWindowIndex = index;
            });
          },
          itemCount: events.length,
          itemBuilder: (context, cardIndex) {
            final event = events[cardIndex].data() as Map<String, dynamic>;
            final date =
                (event['date'] as Timestamp?)?.toDate() ?? DateTime.now();
            final daysUntil = date.difference(DateTime.now()).inDays;
            final isSoon = daysUntil <= 3;
            final category = event['category'] ?? 'Workshop';
            final categoryColor = _getEventCategoryColor(category);
            final imageUrl =
                event['imageUrl'] ?? _getEventPlaceholder(category);
            final isLocalImage = imageUrl.startsWith('/');
            final currentParticipants = event['participants'] ?? 0;
            final maxParticipants = event['maxParticipants'] ?? 1;
            final userId = FirebaseAuth.instance.currentUser?.uid;
            final joinedUsers = List<String>.from(event['joinedUsers'] ?? []);
            final hasJoined = userId != null && joinedUsers.contains(userId);

            return GestureDetector(
              onDoubleTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const EventsPage()),
              ),
              child: Container(
                height: ScalingUtils.getResponsiveDimension(60.0),
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      categoryColor.withOpacity(0.15),
                      categoryColor.withOpacity(0.05),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(
                    ScalingUtils.getResponsiveDimension(20.0),
                  ),
                  border: Border.all(
                    color: categoryColor.withOpacity(0.3),
                    width: 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.grey.withOpacity(0.1),
                      spreadRadius: 1,
                      blurRadius: 5,
                      offset: const Offset(0, 3),
                    ),
                    BoxShadow(
                      color: categoryColor.withOpacity(0.1),
                      blurRadius: 10,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    // Event Image Background with Gradient Overlay
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(
                          ScalingUtils.getResponsiveDimension(20.0),
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Colors.black.withOpacity(0.3),
                              ],
                            ),
                          ),
                          child: isLocalImage
                              ? Image.file(
                                  File(imageUrl),
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) {
                                    return Container(
                                      color: categoryColor.withOpacity(0.1),
                                      child: Center(
                                        child: Icon(
                                          Icons.event,
                                          size:
                                              ScalingUtils.getResponsiveDimension(
                                                40.0,
                                              ),
                                          color: categoryColor.withOpacity(0.5),
                                        ),
                                      ),
                                    );
                                  },
                                )
                              : Image.network(
                                  imageUrl,
                                  fit: BoxFit.cover,
                                  loadingBuilder:
                                      (context, child, loadingProgress) {
                                        if (loadingProgress == null)
                                          return child;
                                        return Container(
                                          color: categoryColor.withOpacity(0.1),
                                          child: Center(
                                            child: CircularProgressIndicator(
                                              value:
                                                  loadingProgress
                                                          .expectedTotalBytes !=
                                                      null
                                                  ? loadingProgress
                                                            .cumulativeBytesLoaded /
                                                        loadingProgress
                                                            .expectedTotalBytes!
                                                  : null,
                                              color: categoryColor,
                                            ),
                                          ),
                                        );
                                      },
                                  errorBuilder: (context, error, stackTrace) {
                                    return Container(
                                      color: categoryColor.withOpacity(0.1),
                                      child: Center(
                                        child: Icon(
                                          Icons.event,
                                          size:
                                              ScalingUtils.getResponsiveDimension(
                                                40.0,
                                              ),
                                          color: categoryColor.withOpacity(0.5),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ),
                    ),

                    // Content Overlay
                    Positioned.fill(
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              Colors.black.withOpacity(0.6),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(
                            ScalingUtils.getResponsiveDimension(20.0),
                          ),
                        ),
                      ),
                    ),

                    // Event Content
                    Padding(
                      padding: EdgeInsets.all(
                        ScalingUtils.getResponsiveDimension(13.0),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // Top Row: Category and Status
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal:
                                      ScalingUtils.getResponsiveDimension(8.0),
                                  vertical: ScalingUtils.getResponsiveDimension(
                                    4.0,
                                  ),
                                ),
                                decoration: BoxDecoration(
                                  color: categoryColor,
                                  borderRadius: BorderRadius.circular(
                                    ScalingUtils.getResponsiveDimension(8.0),
                                  ),
                                ),
                                child: Text(
                                  category.toUpperCase(),
                                  style: GoogleFonts.poppins(
                                    fontSize:
                                        ScalingUtils.getResponsiveFontSize(
                                          10.0,
                                        ),
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),

                              // Status indicators
                              Row(
                                children: [
                                  if (isSoon)
                                    Container(
                                      padding: EdgeInsets.symmetric(
                                        horizontal:
                                            ScalingUtils.getResponsiveDimension(
                                              8.0,
                                            ),
                                        vertical:
                                            ScalingUtils.getResponsiveDimension(
                                              4.0,
                                            ),
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.orange.withOpacity(0.9),
                                        borderRadius: BorderRadius.circular(
                                          ScalingUtils.getResponsiveDimension(
                                            8.0,
                                          ),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.access_time_filled,
                                            size:
                                                ScalingUtils.getResponsiveDimension(
                                                  10.0,
                                                ),
                                            color: Colors.white,
                                          ),
                                          SizedBox(
                                            width:
                                                ScalingUtils.getResponsiveDimension(
                                                  4.0,
                                                ),
                                          ),
                                          Text(
                                            'SOON',
                                            style: GoogleFonts.poppins(
                                              fontSize:
                                                  ScalingUtils.getResponsiveFontSize(
                                                    10.0,
                                                  ),
                                              fontWeight: FontWeight.w700,
                                              color: Colors.white,
                                              letterSpacing: 0.5,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  if (hasJoined)
                                    Container(
                                      margin: EdgeInsets.only(
                                        left:
                                            ScalingUtils.getResponsiveDimension(
                                              8.0,
                                            ),
                                      ),
                                      padding: EdgeInsets.symmetric(
                                        horizontal:
                                            ScalingUtils.getResponsiveDimension(
                                              8.0,
                                            ),
                                        vertical:
                                            ScalingUtils.getResponsiveDimension(
                                              4.0,
                                            ),
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.green.withOpacity(0.9),
                                        borderRadius: BorderRadius.circular(
                                          ScalingUtils.getResponsiveDimension(
                                            8.0,
                                          ),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.check_circle,
                                            size:
                                                ScalingUtils.getResponsiveDimension(
                                                  10.0,
                                                ),
                                            color: Colors.white,
                                          ),
                                          SizedBox(
                                            width:
                                                ScalingUtils.getResponsiveDimension(
                                                  4.0,
                                                ),
                                          ),
                                          Text(
                                            'JOINED',
                                            style: GoogleFonts.poppins(
                                              fontSize:
                                                  ScalingUtils.getResponsiveFontSize(
                                                    10.0,
                                                  ),
                                              fontWeight: FontWeight.w700,
                                              color: Colors.white,
                                              letterSpacing: 0.5,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),

                          // Middle: Event Title
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                event['title'] ?? 'Upcoming Event',
                                style: GoogleFonts.poppins(
                                  fontSize: ScalingUtils.getResponsiveFontSize(
                                    16.0,
                                  ),
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              SizedBox(
                                height: ScalingUtils.getResponsiveDimension(
                                  4.0,
                                ),
                              ),
                              Text(
                                DateFormat('EEE, MMM d').format(date),
                                style: GoogleFonts.poppins(
                                  fontSize: ScalingUtils.getResponsiveFontSize(
                                    12.0,
                                  ),
                                  color: Colors.white.withOpacity(0.9),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),

                          // Bottom Row: Details and Participants
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              // Event Details
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.access_time,
                                          size:
                                              ScalingUtils.getResponsiveDimension(
                                                10.0,
                                              ),
                                          color: Colors.white.withOpacity(0.8),
                                        ),
                                        SizedBox(
                                          width:
                                              ScalingUtils.getResponsiveDimension(
                                                4.0,
                                              ),
                                        ),
                                        Expanded(
                                          child: Text(
                                            event['time'] ?? 'TBA',
                                            style: GoogleFonts.poppins(
                                              fontSize:
                                                  ScalingUtils.getResponsiveFontSize(
                                                    10.0,
                                                  ),
                                              color: Colors.white.withOpacity(
                                                0.8,
                                              ),
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                    SizedBox(
                                      height:
                                          ScalingUtils.getResponsiveDimension(
                                            2.0,
                                          ),
                                    ),
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.location_on,
                                          size:
                                              ScalingUtils.getResponsiveDimension(
                                                10.0,
                                              ),
                                          color: Colors.white.withOpacity(0.8),
                                        ),
                                        SizedBox(
                                          width:
                                              ScalingUtils.getResponsiveDimension(
                                                4.0,
                                              ),
                                        ),
                                        Expanded(
                                          child: Text(
                                            event['location'] ?? 'TBA',
                                            style: GoogleFonts.poppins(
                                              fontSize:
                                                  ScalingUtils.getResponsiveFontSize(
                                                    10.0,
                                                  ),
                                              color: Colors.white.withOpacity(
                                                0.8,
                                              ),
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),

                              SizedBox(
                                width: ScalingUtils.getResponsiveDimension(8.0),
                              ),

                              // Participants
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.people,
                                        size:
                                            ScalingUtils.getResponsiveDimension(
                                              10.0,
                                            ),
                                        color: Colors.white.withOpacity(0.8),
                                      ),
                                      SizedBox(
                                        width:
                                            ScalingUtils.getResponsiveDimension(
                                              4.0,
                                            ),
                                      ),
                                      Text(
                                        '$currentParticipants/$maxParticipants',
                                        style: GoogleFonts.poppins(
                                          fontSize:
                                              ScalingUtils.getResponsiveFontSize(
                                                10.0,
                                              ),
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                  SizedBox(
                                    height: ScalingUtils.getResponsiveDimension(
                                      2.0,
                                    ),
                                  ),
                                  Container(
                                    width: ScalingUtils.getResponsiveDimension(
                                      60.0,
                                    ),
                                    height: ScalingUtils.getResponsiveDimension(
                                      4.0,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.3),
                                      borderRadius: BorderRadius.circular(2.0),
                                    ),
                                    child: LinearProgressIndicator(
                                      value:
                                          currentParticipants / maxParticipants,
                                      backgroundColor: Colors.transparent,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        currentParticipants >= maxParticipants
                                            ? Colors.red
                                            : Colors.green,
                                      ),
                                      borderRadius: BorderRadius.circular(2.0),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // Indicator dots for multiple events
                    if (events.length > 1)
                      Positioned(
                        top: ScalingUtils.getResponsiveDimension(8.0),
                        right: ScalingUtils.getResponsiveDimension(8.0),
                        child: Row(
                          children: [
                            ...List.generate(events.length, (index) {
                              return Container(
                                margin: EdgeInsets.symmetric(
                                  horizontal:
                                      ScalingUtils.getResponsiveDimension(2.0),
                                ),
                                width: ScalingUtils.getResponsiveDimension(6.0),
                                height: ScalingUtils.getResponsiveDimension(
                                  6.0,
                                ),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: index == cardIndex
                                      ? Colors.white
                                      : Colors.white.withOpacity(0.5),
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  // Add this helper method to get event placeholder images
  String _getEventPlaceholder(String category) {
    final Map<String, String> eventPlaceholders = {
      'Workshop':
          'https://images.unsplash.com/photo-1542744173-8e7e53415bb0?w=800&q=80',
      'Fitness':
          'https://images.unsplash.com/photo-1534438327276-14e5300c3a48?w=800&q=80',
      'Cooking':
          'https://images.unsplash.com/photo-1556909114-f6e7ad7d3136?w=800&q=80',
      'Wellness':
          'https://images.unsplash.com/photo-1506126613408-eca07ce68773?w=800&q=80',
      'Social':
          'https://images.unsplash.com/photo-1511578314322-379afb476865?w=800&q=80',
      'Educational':
          'https://images.unsplash.com/photo-1503676260728-1c00da094a0b?w=800&q=80',
      'Learning':
          'https://images.unsplash.com/photo-1503676260728-1c00da094a0b?w=800&q=80',
    };

    return eventPlaceholders[category] ?? eventPlaceholders['Workshop']!;
  }

  Widget _buildChallengeWindow(
    BuildContext context,
    List<DocumentSnapshot> challenges,
    int currentIndex,
  ) {
    if (challenges.isEmpty) {
      return _buildStaticNavigationBox(
        context: context,
        title: 'Challenges',
        subtitle: 'Compete with friends',
        icon: Icons.emoji_events_outlined,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const ChallengesPage()),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(
        ScalingUtils.getResponsiveDimension(20.0),
      ),
      child: SizedBox(
        height: ScalingUtils.getResponsiveDimension(60.0),
        child: PageView.builder(
          controller: _challengePageController,
          onPageChanged: (index) {
            setState(() {
              _currentChallengeWindowIndex = index;
            });
          },
          itemCount: challenges.length,
          itemBuilder: (context, cardIndex) {
            final challenge =
                challenges[cardIndex].data() as Map<String, dynamic>;
            final endDate =
                (challenge['endDate'] as Timestamp?)?.toDate() ??
                DateTime.now();
            final daysLeft = endDate.difference(DateTime.now()).inDays;
            final iconData = _getChallengeIconData(
              challenge['icon'] ?? 'emoji_events',
            );
            final progress = (challenge['progress'] ?? 0.0).toDouble();
            final challengeColor =
                _parseChallengeColor(challenge['color']) ??
                const Color.fromARGB(255, 233, 96, 17);

            return GestureDetector(
              onDoubleTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const ChallengesPage()),
              ),
              child: Container(
                height: ScalingUtils.getResponsiveDimension(60.0),
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      challengeColor.withOpacity(0.15),
                      challengeColor.withOpacity(0.05),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(
                    ScalingUtils.getResponsiveDimension(20.0),
                  ),
                  border: Border.all(
                    color: challengeColor.withOpacity(0.3),
                    width: 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.grey.withOpacity(0.1),
                      spreadRadius: 1,
                      blurRadius: 5,
                      offset: const Offset(0, 3),
                    ),
                    BoxShadow(
                      color: challengeColor.withOpacity(0.1),
                      blurRadius: 10,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    // Background pattern
                    Positioned(
                      right: ScalingUtils.getResponsiveDimension(-10.0),
                      bottom: ScalingUtils.getResponsiveDimension(-10.0),
                      child: Icon(
                        iconData,
                        size: ScalingUtils.getResponsiveDimension(80.0),
                        color: challengeColor.withOpacity(0.1),
                      ),
                    ),

                    // Content
                    Padding(
                      padding: EdgeInsets.all(
                        ScalingUtils.getResponsiveDimension(13.0),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal:
                                      ScalingUtils.getResponsiveDimension(8.0),
                                  vertical: ScalingUtils.getResponsiveDimension(
                                    4.0,
                                  ),
                                ),
                                decoration: BoxDecoration(
                                  color: challengeColor,
                                  borderRadius: BorderRadius.circular(
                                    ScalingUtils.getResponsiveDimension(8.0),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.bolt,
                                      size: ScalingUtils.getResponsiveDimension(
                                        10.0,
                                      ),
                                      color: Colors.white,
                                    ),
                                    SizedBox(
                                      width:
                                          ScalingUtils.getResponsiveDimension(
                                            4.0,
                                          ),
                                    ),
                                    Text(
                                      'Challenge',
                                      style: GoogleFonts.poppins(
                                        fontSize:
                                            ScalingUtils.getResponsiveFontSize(
                                              10.0,
                                            ),
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal:
                                      ScalingUtils.getResponsiveDimension(8.0),
                                  vertical: ScalingUtils.getResponsiveDimension(
                                    4.0,
                                  ),
                                ),
                                decoration: BoxDecoration(
                                  color: daysLeft <= 2
                                      ? Colors.red.shade100
                                      : Colors.orange.shade100,
                                  borderRadius: BorderRadius.circular(
                                    ScalingUtils.getResponsiveDimension(8.0),
                                  ),
                                ),
                                child: Text(
                                  '$daysLeft days',
                                  style: GoogleFonts.poppins(
                                    fontSize:
                                        ScalingUtils.getResponsiveFontSize(
                                          10.0,
                                        ),
                                    fontWeight: FontWeight.w600,
                                    color: daysLeft <= 2
                                        ? Colors.red
                                        : Colors.orange,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(
                            height: ScalingUtils.getResponsiveDimension(8.0),
                          ),

                          // Challenge Title
                          Text(
                            challenge['title'] ?? 'Active Challenge',
                            style: GoogleFonts.poppins(
                              fontSize: ScalingUtils.getResponsiveFontSize(
                                14.0,
                              ),
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),

                          // Progress
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Progress',
                                    style: GoogleFonts.poppins(
                                      fontSize:
                                          ScalingUtils.getResponsiveFontSize(
                                            10.0,
                                          ),
                                      color: Colors.grey[600],
                                    ),
                                  ),
                                  Text(
                                    '${(progress * 100).toStringAsFixed(0)}%',
                                    style: GoogleFonts.poppins(
                                      fontSize:
                                          ScalingUtils.getResponsiveFontSize(
                                            12.0,
                                          ),
                                      fontWeight: FontWeight.w600,
                                      color: challengeColor,
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(
                                height: ScalingUtils.getResponsiveDimension(
                                  4.0,
                                ),
                              ),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  ScalingUtils.getResponsiveDimension(4.0),
                                ),
                                child: LinearProgressIndicator(
                                  value: progress,
                                  minHeight:
                                      ScalingUtils.getResponsiveDimension(6.0),
                                  backgroundColor: Colors.grey[200],
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    challengeColor,
                                  ),
                                ),
                              ),
                            ],
                          ),

                          // Reward and Participants
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Text(
                                  'Reward: ${challenge['reward'] ?? 'Badge'}',
                                  style: GoogleFonts.poppins(
                                    fontSize:
                                        ScalingUtils.getResponsiveFontSize(
                                          10.0,
                                        ),
                                    color: challengeColor,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                SizedBox(
                                  height: ScalingUtils.getResponsiveDimension(
                                    4.0,
                                  ),
                                ),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      '${challenges.length} challenges active',
                                      style: GoogleFonts.poppins(
                                        fontSize:
                                            ScalingUtils.getResponsiveFontSize(
                                              10.0,
                                            ),
                                        color: Colors.grey[500],
                                      ),
                                    ),
                                    Text(
                                      'Swipe to view next',
                                      style: GoogleFonts.poppins(
                                        fontSize:
                                            ScalingUtils.getResponsiveFontSize(
                                              9.0,
                                            ),
                                        color: challengeColor.withOpacity(0.8),
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Indicator dot (if multiple challenges)
                    if (challenges.length > 1)
                      Positioned(
                        top: ScalingUtils.getResponsiveDimension(8.0),
                        right: ScalingUtils.getResponsiveDimension(8.0),
                        child: Row(
                          children: [
                            ...List.generate(challenges.length, (index) {
                              return Container(
                                margin: EdgeInsets.symmetric(
                                  horizontal:
                                      ScalingUtils.getResponsiveDimension(1.0),
                                ),
                                width: ScalingUtils.getResponsiveDimension(6.0),
                                height: ScalingUtils.getResponsiveDimension(
                                  6.0,
                                ),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: index == cardIndex
                                      ? Colors.white
                                      : Colors.white.withOpacity(0.5),
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildLoadingOscillationWindows() {
    return Column(
      children: [
        Container(
          height: ScalingUtils.getResponsiveDimension(60.0),
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.grey[100],
            borderRadius: BorderRadius.circular(
              ScalingUtils.getResponsiveDimension(20.0),
            ),
          ),
          child: Center(
            child: CircularProgressIndicator(
              color: const Color.fromARGB(255, 233, 96, 17),
              strokeWidth: ScalingUtils.getResponsiveDimension(2.0),
            ),
          ),
        ),
        SizedBox(height: ScalingUtils.getResponsiveDimension(12.0)),
        Container(
          height: ScalingUtils.getResponsiveDimension(60.0),
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.grey[100],
            borderRadius: BorderRadius.circular(
              ScalingUtils.getResponsiveDimension(20.0),
            ),
          ),
          child: Center(
            child: CircularProgressIndicator(
              color: const Color.fromARGB(255, 233, 96, 17),
              strokeWidth: ScalingUtils.getResponsiveDimension(2.0),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStaticNavigationBoxes(BuildContext context) {
    return Column(
      children: [
        _buildStaticNavigationBox(
          context: context,
          title: 'Events',
          subtitle: 'Join community events',
          icon: Icons.event_outlined,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const EventsPage()),
          ),
        ),
        SizedBox(height: ScalingUtils.getResponsiveDimension(12.0)),
        _buildStaticNavigationBox(
          context: context,
          title: 'Challenges',
          subtitle: 'Compete with friends',
          icon: Icons.emoji_events_outlined,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const ChallengesPage()),
          ),
        ),
      ],
    );
  }

  Widget _buildStaticNavigationBox({
    required BuildContext context,
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: ScalingUtils.getResponsiveDimension(60.0),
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
        child: Stack(
          children: [
            Positioned(
              right: ScalingUtils.getResponsiveDimension(-10.0),
              bottom: ScalingUtils.getResponsiveDimension(-10.0),
              child: Icon(
                icon,
                size: ScalingUtils.getResponsiveDimension(80.0),
                color: const Color.fromARGB(255, 233, 96, 17).withOpacity(0.1),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: ScalingUtils.getResponsiveDimension(16.0),
                vertical: ScalingUtils.getResponsiveDimension(13.0),
              ),
              child: Row(
                children: [
                  Container(
                    width: ScalingUtils.getResponsiveDimension(44.0),
                    height: ScalingUtils.getResponsiveDimension(44.0),
                    decoration: BoxDecoration(
                      color: const Color.fromARGB(
                        255,
                        233,
                        96,
                        17,
                      ).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(
                        ScalingUtils.getResponsiveDimension(12.0),
                      ),
                    ),
                    child: Icon(
                      icon,
                      color: const Color.fromARGB(255, 233, 96, 17),
                      size: ScalingUtils.getResponsiveDimension(24.0),
                    ),
                  ),
                  SizedBox(width: ScalingUtils.getResponsiveDimension(14.0)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          title,
                          style: GoogleFonts.poppins(
                            fontSize: ScalingUtils.getResponsiveFontSize(14.0),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          subtitle,
                          style: GoogleFonts.poppins(
                            fontSize: ScalingUtils.getResponsiveFontSize(12.0),
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: ScalingUtils.getResponsiveDimension(8.0),
                      vertical: ScalingUtils.getResponsiveDimension(4.0),
                    ),
                    decoration: BoxDecoration(
                      color: const Color.fromARGB(
                        255,
                        233,
                        96,
                        17,
                      ).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(
                        ScalingUtils.getResponsiveDimension(8.0),
                      ),
                    ),
                    child: Text(
                      'View All',
                      style: GoogleFonts.poppins(
                        fontSize: ScalingUtils.getResponsiveFontSize(10.0),
                        color: const Color.fromARGB(255, 233, 96, 17),
                        fontWeight: FontWeight.w600,
                      ),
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

  Widget _buildDirectorySection(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        minHeight: MediaQuery.of(context).size.height - 200,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            spreadRadius: 1,
            blurRadius: 5,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 8),
            child: Text(
              "Packed 42",
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(18.0),
                fontWeight: FontWeight.w700,
                color: const Color.fromARGB(255, 255, 123, 57),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Our Story",
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(14.0),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  "Packed 42 was created to bridge the gap between financial accessibility and healthy living. \n\nWe started with a simple idea: ordering food should also help you understand what you're eating and how it fits your goals. \n\nWith calorie tracking, meal scheduling, progress reminders, and a supportive community, we make food delivery smarter and healthier.\n\nPacked 42: eat better, spend lesser, live healthier.",
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(12.0),
                    color: Colors.grey[700],
                  ),
                ),
                const SizedBox(height: 30),
                Text(
                  "Partners",
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(14.0),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  "We collaborate with local gyms, nutritionists, and wellness brands to support your health journey.",
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(12.0),
                    color: Colors.grey[700],
                  ),
                ),
                const SizedBox(height: 30),
                Text(
                  "Source of Goods and Ingredients",
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(14.0),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  "Our ingredients are sourced from trusted local farms and organic suppliers to ensure quality and freshness.",
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(12.0),
                    color: Colors.grey[700],
                  ),
                ),
                const SizedBox(height: 30),
                ElevatedButton(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Collaborate/Join Us functionality coming soon!',
                        ),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color.fromARGB(255, 255, 123, 57),
                    padding: const EdgeInsets.all(12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  child: Center(
                    child: Text(
                      'Collaborate/Join Us',
                      style: GoogleFonts.poppins(
                        fontSize: ScalingUtils.getResponsiveFontSize(16.0),
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 30),
                Text(
                  "Contact Us",
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(14.0),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  "Reach out to us at packed42@gmail.com or call us at +673 8148017.",
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(12.0),
                    color: Colors.grey[700],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: ClipRRect(
              child: SizedBox(
                width: 200,
                height: 200,
                child: Image.asset(
                  'assets/img/fruitup.jpg',
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) {
                    return Container(
                      color: Colors.grey[300],
                      child: Icon(
                        Icons.broken_image,
                        size: 40,
                        color: Colors.grey[600],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFriendsLoading() {
    return Container(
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(
              left: ScalingUtils.getResponsiveDimension(16.0),
              top: ScalingUtils.getResponsiveDimension(16.0),
            ),
            child: Text(
              "Your friends",
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(18.0),
                fontWeight: FontWeight.w500,
                color: const Color.fromARGB(255, 0, 0, 0),
              ),
            ),
          ),
          Container(
            height: ScalingUtils.getResponsiveDimension(155.0),
            padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16.0)),
            child: Row(
              children: [
                Expanded(
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: 3,
                    itemBuilder: (context, index) {
                      return Padding(
                        padding: EdgeInsets.only(
                          left: index == 0
                              ? 0
                              : ScalingUtils.getResponsiveDimension(6.0),
                          right: ScalingUtils.getResponsiveDimension(6.0),
                        ),
                        child: Container(
                          width: ScalingUtils.getResponsiveDimension(140.0),
                          decoration: BoxDecoration(
                            color: Colors.grey[100],
                            borderRadius: BorderRadius.circular(
                              ScalingUtils.getResponsiveDimension(12.0),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                SizedBox(width: ScalingUtils.getResponsiveDimension(6.0)),
                Container(
                  width: ScalingUtils.getResponsiveDimension(36.0),
                  height: ScalingUtils.getResponsiveDimension(145.0),
                  decoration: BoxDecoration(
                    color: Colors.grey[100],
                    borderRadius: BorderRadius.circular(
                      ScalingUtils.getResponsiveDimension(11.0),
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

  Widget _buildActivitiesLoading() {
    return Container(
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(
              left: ScalingUtils.getResponsiveDimension(16.0),
              top: ScalingUtils.getResponsiveDimension(16.0),
              bottom: ScalingUtils.getResponsiveDimension(1.0),
            ),
            child: Text(
              "Friend Activity",
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(18.0),
                fontWeight: FontWeight.w500,
                color: const Color.fromARGB(255, 0, 0, 0),
              ),
            ),
          ),
          Container(
            height: ScalingUtils.getResponsiveDimension(200.0),
            padding: EdgeInsets.only(
              top: ScalingUtils.getResponsiveDimension(6.0),
            ),
            child: Center(
              child: CircularProgressIndicator(
                color: const Color.fromARGB(255, 233, 96, 17),
                strokeWidth: ScalingUtils.getResponsiveDimension(2.0),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorContainer(String message) {
    return Container(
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16.0)),
            child: Text(
              message,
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

  String _getTimeAgo(DateTime date) {
    final now = DateTime.now();
    final difference = now.difference(date);

    if (difference.inMinutes < 1) {
      return 'Just now';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h ago';
    } else {
      return '${difference.inDays}d ago';
    }
  }
}
