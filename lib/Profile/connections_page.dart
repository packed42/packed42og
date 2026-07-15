import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/community_service.dart';
import '../scaling_utils.dart';
import '../Community/profile_view.dart';

class ConnectionsPage extends StatefulWidget {
  const ConnectionsPage({super.key});

  @override
  State<ConnectionsPage> createState() => _ConnectionsPageState();
}

class _ConnectionsPageState extends State<ConnectionsPage> {
  final CommunityService _communityService = CommunityService();
  final _searchController = TextEditingController();
  String _searchQuery = '';

  User? get _currentUser => FirebaseAuth.instance.currentUser;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ScalingUtils.initializeWithContext(context);
    final user = _currentUser;

    if (user == null || user.isAnonymous) {
      return _buildNotSignedInView(context);
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF5F5F5),
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Friends',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            fontSize: ScalingUtils.getResponsiveFontSize(18),
            color: Colors.black,
          ),
        ),
        actions: [
          IconButton(
            icon: Container(
              width: ScalingUtils.getResponsiveDimension(36),
              height: ScalingUtils.getResponsiveDimension(36),
              decoration: BoxDecoration(
                color: const Color(0xFFE96011),
                borderRadius: BorderRadius.circular(
                  ScalingUtils.getResponsiveDimension(10),
                ),
              ),
              child: Icon(
                Icons.person_add_outlined,
                color: Colors.white,
                size: ScalingUtils.getResponsiveDimension(18),
              ),
            ),
            onPressed: () => _showAddConnectionDialog(context),
          ),
          SizedBox(width: ScalingUtils.getResponsiveDimension(8)),
        ],
      ),
      body: Column(
        children: [
          _buildSearchBar(),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _communityService.getUserFriends(user.uid),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return _buildLoadingView();
                }
                if (snapshot.hasError) {
                  return _buildErrorView(
                    'Could not load friends: ${snapshot.error}',
                  );
                }
                final docs = snapshot.data?.docs ?? [];
                final friends = docs
                    .map(
                      (d) => {
                        ...d.data() as Map<String, dynamic>,
                        'docId': d.id,
                      },
                    )
                    .toList();
                final filtered = _searchQuery.isEmpty
                    ? friends
                    : friends
                          .where(
                            (f) => (f['username'] ?? '')
                                .toString()
                                .toLowerCase()
                                .contains(_searchQuery.toLowerCase()),
                          )
                          .toList();

                if (friends.isEmpty) {
                  return _buildNoConnectionsView(context);
                }

                return Column(
                  children: [
                    _buildFriendCount(friends.length),
                    Expanded(
                      child: filtered.isEmpty
                          ? _buildNoSearchResultsView()
                          : ListView.builder(
                              padding: EdgeInsets.fromLTRB(
                                ScalingUtils.getResponsiveDimension(16),
                                0,
                                ScalingUtils.getResponsiveDimension(16),
                                ScalingUtils.getResponsiveDimension(24),
                              ),
                              itemCount: filtered.length,
                              itemBuilder: (ctx, i) {
                                final friend = filtered[i];
                                final docId = friend['docId'] as String? ?? '';
                                return _buildConnectionCard(
                                  friend,
                                  docId,
                                  context,
                                );
                              },
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: ScalingUtils.getResponsiveDimension(16),
        vertical: ScalingUtils.getResponsiveDimension(8),
      ),
      child: Container(
        height: ScalingUtils.getResponsiveDimension(44),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(
            ScalingUtils.getResponsiveDimension(12),
          ),
        ),
        child: TextField(
          controller: _searchController,
          onChanged: (v) => setState(() => _searchQuery = v),
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(14),
          ),
          decoration: InputDecoration(
            hintText: 'Search friends...',
            hintStyle: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(14),
              color: Colors.grey[400],
            ),
            prefixIcon: Icon(
              Icons.search,
              color: Colors.grey[400],
              size: ScalingUtils.getResponsiveDimension(20),
            ),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: Icon(
                      Icons.close,
                      color: Colors.grey[400],
                      size: ScalingUtils.getResponsiveDimension(18),
                    ),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : null,
            border: InputBorder.none,
            contentPadding: EdgeInsets.symmetric(
              vertical: ScalingUtils.getResponsiveDimension(12),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFriendCount(int count) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        ScalingUtils.getResponsiveDimension(20),
        ScalingUtils.getResponsiveDimension(4),
        ScalingUtils.getResponsiveDimension(20),
        ScalingUtils.getResponsiveDimension(8),
      ),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: ScalingUtils.getResponsiveDimension(10),
              vertical: ScalingUtils.getResponsiveDimension(4),
            ),
            decoration: BoxDecoration(
              color: const Color(0xFFE96011).withValues(alpha: 0.1),
            ),

            child: Text(
              '$count ${count == 1 ? 'friend' : 'friends'}',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(12),
                fontWeight: FontWeight.w600,
                color: const Color(0xFFE96011),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConnectionCard(
    Map<String, dynamic> friend,
    String friendDocId,
    BuildContext context,
  ) {
    final username = friend['username'] ?? 'Unknown';
    final status = friend['status'] ?? 'offline';
    final joinDate = friend['addedAt'];

    final initials = username.isNotEmpty
        ? username
              .trim()
              .split(' ')
              .map((w) => w.isNotEmpty ? w[0] : '')
              .take(2)
              .join()
              .toUpperCase()
        : '?';

    return Container(
      margin: EdgeInsets.only(bottom: ScalingUtils.getResponsiveDimension(10)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(16),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(16),
        ),
        onTap: () => _viewFriendProfile(friend, friendDocId),
        child: Padding(
          padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(14)),
          child: Row(
            children: [
              Stack(
                children: [
                  _FriendAvatar(
                    userId: friendDocId,
                    initials: initials,
                    size: ScalingUtils.getResponsiveDimension(50),
                    fontSize: ScalingUtils.getResponsiveFontSize(18),
                  ),
                  Positioned(
                    right: 1,
                    bottom: 1,
                    child: Container(
                      width: ScalingUtils.getResponsiveDimension(12),
                      height: ScalingUtils.getResponsiveDimension(12),
                      decoration: BoxDecoration(
                        color: _getStatusColor(status),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(width: ScalingUtils.getResponsiveDimension(14)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      username,
                      style: GoogleFonts.poppins(
                        fontSize: ScalingUtils.getResponsiveFontSize(15),
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                    ),
                    if (joinDate != null)
                      Text(
                        'Friends since ${_formatJoinDate(joinDate)}',
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(11),
                          color: Colors.grey[500],
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(
                  Icons.more_vert,
                  color: Colors.grey[400],
                  size: ScalingUtils.getResponsiveDimension(20),
                ),
                onPressed: () =>
                    _showConnectionMenu(friend, friendDocId, context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showConnectionMenu(
    Map<String, dynamic> friend,
    String friendDocId,
    BuildContext context,
  ) {
    showModalBottomSheet(
      context: context,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(ScalingUtils.getResponsiveDimension(20)),
        ),
      ),
      backgroundColor: Colors.white,
      builder: (ctx) {
        final username = friend['username'] ?? 'this user';
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.symmetric(
              vertical: ScalingUtils.getResponsiveDimension(8),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: ScalingUtils.getResponsiveDimension(36),
                  height: ScalingUtils.getResponsiveDimension(4),
                  margin: EdgeInsets.only(
                    bottom: ScalingUtils.getResponsiveDimension(12),
                  ),
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: ScalingUtils.getResponsiveDimension(20),
                    vertical: ScalingUtils.getResponsiveDimension(8),
                  ),
                  child: Text(
                    username,
                    style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(16),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                _buildMenuOption(
                  ctx,
                  icon: Icons.person_outline,
                  label: 'View Profile',
                  onTap: () {
                    Navigator.pop(ctx);
                    _viewFriendProfile(friend, friendDocId);
                  },
                ),
                _buildMenuOption(
                  ctx,
                  icon: Icons.notifications_outlined,
                  label: 'Send Reminder',
                  onTap: () {
                    Navigator.pop(ctx);
                    _sendReminder(friend);
                  },
                ),
                Divider(
                  height: 1,
                  color: Colors.grey[100],
                  indent: ScalingUtils.getResponsiveDimension(20),
                ),
                _buildMenuOption(
                  ctx,
                  icon: Icons.person_remove_outlined,
                  label: 'Remove Friend',
                  textColor: Colors.red,
                  iconColor: Colors.red,
                  onTap: () {
                    Navigator.pop(ctx);
                    _removeFriend(friend, friendDocId, context);
                  },
                ),
                SizedBox(height: ScalingUtils.getResponsiveDimension(8)),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMenuOption(
    BuildContext ctx, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color? textColor,
    Color? iconColor,
  }) {
    return ListTile(
      leading: Icon(
        icon,
        color: iconColor ?? Colors.black87,
        size: ScalingUtils.getResponsiveDimension(22),
      ),
      title: Text(
        label,
        style: GoogleFonts.poppins(
          fontSize: ScalingUtils.getResponsiveFontSize(14),
          color: textColor ?? Colors.black87,
        ),
      ),
      onTap: onTap,
      contentPadding: EdgeInsets.symmetric(
        horizontal: ScalingUtils.getResponsiveDimension(20),
      ),
    );
  }

  void _viewFriendProfile(Map<String, dynamic> friend, String friendDocId) {
    final userId = friend['userId'] ?? friendDocId;
    final username = friend['username'] ?? 'User';
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProfileView(userId: userId, username: username),
      ),
    );
  }

  Future<void> _sendReminder(Map<String, dynamic> friend) async {
    final user = _currentUser;
    if (user == null) return;
    try {
      await _communityService.sendReminder(user.uid, friend['userId']);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Reminder sent to ${friend['username']}'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to send reminder: $e'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _removeFriend(
    Map<String, dynamic> friend,
    String friendDocId,
    BuildContext context,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Remove Friend',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(16),
            fontWeight: FontWeight.w600,
          ),
        ),
        content: Text(
          'Remove ${friend['username']} from your friends?',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(13),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Cancel',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(14),
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await _communityService.removeFriend(friendDocId);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        '${friend['username']} removed from friends',
                      ),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Error: $e'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(
                  ScalingUtils.getResponsiveDimension(10),
                ),
              ),
            ),
            child: Text(
              'Remove',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddConnectionDialog(BuildContext context) async {
    final user = _currentUser;
    if (user == null) return;

    String ownCode = '';
    try {
      final result = await _communityService.getUserFriendCode();
      ownCode = result['friendCode'] ?? '';
    } catch (_) {}

    if (!context.mounted) return;

    final codeController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Add Friend',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(17),
            fontWeight: FontWeight.w600,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (ownCode.isNotEmpty) ...[
                Text(
                  'Your friend code',
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(12),
                    color: Colors.grey[600],
                  ),
                ),
                SizedBox(height: ScalingUtils.getResponsiveDimension(6)),
                GestureDetector(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: ownCode));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Code copied!'),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: ScalingUtils.getResponsiveDimension(12),
                      vertical: ScalingUtils.getResponsiveDimension(10),
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F5F5),
                      borderRadius: BorderRadius.circular(
                        ScalingUtils.getResponsiveDimension(10),
                      ),
                      border: Border.all(
                        color: const Color(0xFFE96011).withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            ownCode,
                            style: GoogleFonts.poppins(
                              fontSize: ScalingUtils.getResponsiveFontSize(15),
                              fontWeight: FontWeight.w600,
                              letterSpacing: 2,
                              color: const Color(0xFFE96011),
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.copy_outlined,
                          size: 18,
                          color: Color(0xFFE96011),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: ScalingUtils.getResponsiveDimension(16)),
                Divider(color: Colors.grey[200]),
                SizedBox(height: ScalingUtils.getResponsiveDimension(12)),
              ],
              Text(
                'Enter a friend code',
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(12),
                  color: Colors.grey[600],
                ),
              ),
              SizedBox(height: ScalingUtils.getResponsiveDimension(6)),
              TextField(
                controller: codeController,
                textCapitalization: TextCapitalization.characters,
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(14),
                  letterSpacing: 1.5,
                ),
                decoration: InputDecoration(
                  hintText: 'e.g. AB12CD',
                  hintStyle: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(13),
                    color: Colors.grey[400],
                    letterSpacing: 0,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(
                      ScalingUtils.getResponsiveDimension(10),
                    ),
                  ),
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: ScalingUtils.getResponsiveDimension(12),
                    vertical: ScalingUtils.getResponsiveDimension(10),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Cancel',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(14),
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              final code = codeController.text.trim().toUpperCase();
              if (code.isEmpty) return;
              Navigator.pop(ctx);
              try {
                await _communityService.addFriendByCode(code);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Friend request sent!'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Error: $e'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE96011),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(
                  ScalingUtils.getResponsiveDimension(10),
                ),
              ),
            ),
            child: Text(
              'Add Friend',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoConnectionsView(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(32)),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: ScalingUtils.getResponsiveDimension(96),
              height: ScalingUtils.getResponsiveDimension(96),
              decoration: BoxDecoration(
                color: const Color(0xFFE96011).withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.group_outlined,
                size: ScalingUtils.getResponsiveDimension(48),
                color: const Color(0xFFE96011),
              ),
            ),
            SizedBox(height: ScalingUtils.getResponsiveDimension(20)),
            Text(
              'No friends yet',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(18),
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
            SizedBox(height: ScalingUtils.getResponsiveDimension(8)),
            Text(
              'Add friends using their unique friend code and track each other\'s progress.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(13),
                color: Colors.grey[500],
              ),
            ),
            SizedBox(height: ScalingUtils.getResponsiveDimension(24)),
            ElevatedButton.icon(
              icon: const Icon(Icons.person_add_outlined),
              label: Text(
                'Add First Friend',
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(14),
                  fontWeight: FontWeight.w600,
                ),
              ),
              onPressed: () => _showAddConnectionDialog(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFE96011),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: EdgeInsets.symmetric(
                  horizontal: ScalingUtils.getResponsiveDimension(24),
                  vertical: ScalingUtils.getResponsiveDimension(12),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(
                    ScalingUtils.getResponsiveDimension(14),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoSearchResultsView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.search_off_outlined,
            size: ScalingUtils.getResponsiveDimension(48),
            color: Colors.grey[400],
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(12)),
          Text(
            'No results for "$_searchQuery"',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(14),
              color: Colors.grey[500],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingView() {
    return const Center(child: CircularProgressIndicator());
  }

  Widget _buildErrorView(String message) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(32)),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: ScalingUtils.getResponsiveDimension(48),
              color: Colors.red[300],
            ),
            SizedBox(height: ScalingUtils.getResponsiveDimension(12)),
            Text(
              message,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(13),
                color: Colors.grey[600],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotSignedInView(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF5F5F5),
        elevation: 0,
        title: Text(
          'Friends',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            fontSize: ScalingUtils.getResponsiveFontSize(18),
            color: Colors.black,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(32)),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.lock_outline,
                size: ScalingUtils.getResponsiveDimension(56),
                color: Colors.grey[400],
              ),
              SizedBox(height: ScalingUtils.getResponsiveDimension(16)),
              Text(
                'Sign in to see friends',
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(17),
                  fontWeight: FontWeight.w600,
                  color: Colors.black87,
                ),
              ),
              SizedBox(height: ScalingUtils.getResponsiveDimension(8)),
              Text(
                'Create an account or sign in to connect with friends.',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(13),
                  color: Colors.grey[500],
                ),
              ),
              SizedBox(height: ScalingUtils.getResponsiveDimension(24)),
              ElevatedButton(
                onPressed: () => Navigator.pushNamed(context, '/login'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFE96011),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      ScalingUtils.getResponsiveDimension(14),
                    ),
                  ),
                  padding: EdgeInsets.symmetric(
                    horizontal: ScalingUtils.getResponsiveDimension(24),
                    vertical: ScalingUtils.getResponsiveDimension(12),
                  ),
                ),
                child: Text(
                  'Sign In',
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(14),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'online':
        return Colors.green;
      case 'away':
        return Colors.orange;
      case 'busy':
        return Colors.red;
      default:
        return Colors.grey[400]!;
    }
  }

  String _formatJoinDate(dynamic date) {
    try {
      DateTime? dt;
      if (date is DateTime) {
        dt = date;
      } else if (date != null) {
        dt = (date as dynamic).toDate();
      }
      if (dt == null) return 'recently';
      final diff = DateTime.now().difference(dt);
      if (diff.inDays > 365) {
        final y = (diff.inDays / 365).floor();
        return '$y ${y == 1 ? 'year' : 'years'} ago';
      } else if (diff.inDays > 30) {
        final m = (diff.inDays / 30).floor();
        return '$m ${m == 1 ? 'month' : 'months'} ago';
      } else if (diff.inDays > 0) {
        return '${diff.inDays} ${diff.inDays == 1 ? 'day' : 'days'} ago';
      } else if (diff.inHours > 0) {
        return '${diff.inHours} ${diff.inHours == 1 ? 'hour' : 'hours'} ago';
      } else {
        return 'just now';
      }
    } catch (_) {
      return 'recently';
    }
  }
}

/// Fetches a friend's photoBase64 from Firestore and displays their avatar.
/// Falls back to orange initials circle if no photo is set.
class _FriendAvatar extends StatelessWidget {
  final String userId;
  final String initials;
  final double size;
  final double fontSize;

  const _FriendAvatar({
    required this.userId,
    required this.initials,
    required this.size,
    required this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot>(
      future: FirebaseFirestore.instance.collection('users').doc(userId).get(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data() as Map<String, dynamic>?;
        final photo = data?['photoBase64'] as String?;
        return _buildCircle(photo);
      },
    );
  }

  Widget _buildCircle(String? photo) {
    if (photo != null && photo.isNotEmpty) {
      return ClipOval(
        child: Image.memory(
          base64Decode(photo),
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: Color(0xFFE96011),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: GoogleFonts.poppins(
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}
