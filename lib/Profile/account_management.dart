import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:packed42/presentation/providers/refresh_service.dart';
import 'personal_info_page.dart';
import 'nutrition_history_page.dart';
import 'notifications_settings_page.dart';
import '../scaling_utils.dart';

class AccountManagementPage extends StatefulWidget {
  const AccountManagementPage({super.key});

  @override
  State<AccountManagementPage> createState() => _AccountManagementPageState();
}

class _AccountManagementPageState extends State<AccountManagementPage> {
  final _auth = FirebaseAuth.instance;
  final _firestore = FirebaseFirestore.instance;

  String _displayName = '';
  String _userEmail = '';
  String _friendCode = '';
  bool _isGuest = false;
  bool _isAdmin = false;
  bool _isLoadingProfile = true;
  String _photoBase64 = '';

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final user = _auth.currentUser;
    if (user == null) {
      setState(() => _isLoadingProfile = false);
      return;
    }
    _isGuest = user.isAnonymous;
    try {
      final doc = await _firestore.collection('users').doc(user.uid).get();
      final data = doc.data() ?? {};
      if (mounted) {
        setState(() {
          _displayName =
              data['username'] ??
              data['realName'] ??
              user.displayName ??
              'User';
          _userEmail = user.email ?? '';
          _friendCode = data['friendCode'] ?? '';
          _isAdmin = data['isAdmin'] == true;
          _photoBase64 = data['photoBase64'] ?? '';
          _isLoadingProfile = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _displayName = user.displayName ?? 'User';
          _userEmail = user.email ?? '';
          _isLoadingProfile = false;
        });
      }
    }
  }

  String get _initials {
    if (_displayName.trim().isEmpty) return '?';
    return _displayName
        .trim()
        .split(' ')
        .map((w) => w.isNotEmpty ? w[0] : '')
        .take(2)
        .join()
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    ScalingUtils.initializeWithContext(context);
    final user = _auth.currentUser;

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
          'Account',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            fontSize: ScalingUtils.getResponsiveFontSize(18),
            color: Colors.black,
          ),
        ),
      ),
      body: _isLoadingProfile
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: EdgeInsets.symmetric(
                horizontal: ScalingUtils.getResponsiveDimension(20),
                vertical: ScalingUtils.getResponsiveDimension(12),
              ),
              children: [
                _buildProfileHeader(),
                SizedBox(height: ScalingUtils.getResponsiveDimension(24)),
                if (!_isGuest) ...[
                  _buildSectionLabel('Account'),
                  _buildSection([
                    _buildTile(
                      icon: Icons.person_outline,
                      iconColor: const Color(0xFFE96011),
                      title: 'Personal Information',
                      subtitle: 'Name, email & contact details',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const PersonalInfoPage(),
                        ),
                      ).then((_) => _loadProfile()),
                    ),
                    _buildDivider(),
                    _buildTile(
                      icon: Icons.lock_outline,
                      iconColor: Colors.blueGrey,
                      title: 'Security',
                      subtitle: 'Password & sign-in methods',
                      onTap: () => _showChangePasswordDialog(context),
                    ),
                  ]),
                  SizedBox(height: ScalingUtils.getResponsiveDimension(20)),
                  _buildSectionLabel('Preferences'),
                  _buildSection([
                    _buildTile(
                      icon: Icons.notifications_outlined,
                      iconColor: Colors.indigo,
                      title: 'Notifications',
                      subtitle: 'Reminders, tips & updates',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const NotificationsSettingsPage(),
                        ),
                      ),
                    ),
                    _buildDivider(),
                    _buildTile(
                      icon: Icons.history_outlined,
                      iconColor: Colors.teal,
                      title: 'Nutrition History',
                      subtitle: 'All-time meal log & data',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const NutritionHistoryPage(),
                        ),
                      ),
                    ),
                  ]),
                  SizedBox(height: ScalingUtils.getResponsiveDimension(28)),
                  _buildSection([
                    _buildTile(
                      icon: Icons.delete_outline,
                      iconColor: Colors.red,
                      title: 'Delete Account',
                      subtitle: 'Permanently remove all data',
                      titleColor: Colors.red,
                      onTap: () => _showDeleteAccountDialog(context),
                    ),
                  ]),
                ],
                if (_isGuest) ...[_buildGuestBanner(context)],
                if (user != null && user.emailVerified == false && !_isGuest)
                  Padding(
                    padding: EdgeInsets.only(
                      top: ScalingUtils.getResponsiveDimension(16),
                    ),
                    child: _buildVerificationBanner(context, user),
                  ),
                SizedBox(height: ScalingUtils.getResponsiveDimension(40)),
              ],
            ),
    );
  }

  Future<void> _pickProfilePhoto(BuildContext context) async {
    final avatarSize = ScalingUtils.getResponsiveDimension(64);
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Text(
              'Profile Photo',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(15),
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(
                Icons.photo_library_outlined,
                color: Color(0xFFE96011),
              ),
              title: Text(
                'Choose from Gallery',
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(14),
                ),
              ),
              onTap: () {
                Navigator.pop(ctx);
                _uploadPhoto(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.camera_alt_outlined,
                color: Color(0xFFE96011),
              ),
              title: Text(
                'Take a Photo',
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(14),
                ),
              ),
              onTap: () {
                Navigator.pop(ctx);
                _uploadPhoto(ImageSource.camera);
              },
            ),
            if (_photoBase64.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: Text(
                  'Remove Photo',
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(14),
                    color: Colors.red,
                  ),
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  final refreshService = Provider.of<RefreshService>(
                    context,
                    listen: false,
                  );
                  final user = _auth.currentUser;
                  if (user == null) return;
                  await _firestore.collection('users').doc(user.uid).update({
                    'photoBase64': FieldValue.delete(),
                  });
                  if (mounted) {
                    setState(() => _photoBase64 = '');
                    refreshService.refresh();
                  }
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _uploadPhoto(ImageSource source) async {
    final refreshService = Provider.of<RefreshService>(context, listen: false);
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      maxWidth: 400,
      maxHeight: 400,
      imageQuality: 75,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final encoded = base64Encode(bytes);
    final user = _auth.currentUser;
    if (user == null) return;
    await _firestore.collection('users').doc(user.uid).update({
      'photoBase64': encoded,
    });
    if (mounted) {
      setState(() => _photoBase64 = encoded);
      refreshService.refresh();
    }
  }

  Widget _buildProfileHeader() {
    final avatarSize = ScalingUtils.getResponsiveDimension(64);
    return Container(
      padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(20)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(20),
        ),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: _isGuest ? null : () => _pickProfilePhoto(context),
            child: Stack(
              children: [
                _photoBase64.isNotEmpty
                    ? ClipOval(
                        child: Image.memory(
                          base64Decode(_photoBase64),
                          width: avatarSize,
                          height: avatarSize,
                          fit: BoxFit.cover,
                        ),
                      )
                    : Container(
                        width: avatarSize,
                        height: avatarSize,
                        decoration: const BoxDecoration(
                          color: Color(0xFFE96011),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          _initials,
                          style: GoogleFonts.poppins(
                            fontSize: ScalingUtils.getResponsiveFontSize(24),
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                if (!_isGuest)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: ScalingUtils.getResponsiveDimension(20),
                      height: ScalingUtils.getResponsiveDimension(20),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE96011),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      child: Icon(
                        Icons.photo_camera,
                        size: ScalingUtils.getResponsiveDimension(11),
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(width: ScalingUtils.getResponsiveDimension(16)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _isGuest ? 'Guest' : _displayName,
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(18),
                          fontWeight: FontWeight.w600,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (_isAdmin)
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: ScalingUtils.getResponsiveDimension(8),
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
                            fontSize: ScalingUtils.getResponsiveFontSize(10),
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
                      fontSize: ScalingUtils.getResponsiveFontSize(12),
                      color: Colors.grey[500],
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                if (_isGuest)
                  Container(
                    margin: EdgeInsets.only(
                      top: ScalingUtils.getResponsiveDimension(4),
                    ),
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
                        fontSize: ScalingUtils.getResponsiveFontSize(11),
                        color: Colors.grey[600],
                      ),
                    ),
                  ),
                if (_friendCode.isNotEmpty && !_isGuest)
                  Padding(
                    padding: EdgeInsets.only(
                      top: ScalingUtils.getResponsiveDimension(4),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.link,
                          size: ScalingUtils.getResponsiveDimension(12),
                          color: Colors.grey[400],
                        ),
                        SizedBox(width: ScalingUtils.getResponsiveDimension(4)),
                        Text(
                          'Code: $_friendCode',
                          style: GoogleFonts.poppins(
                            fontSize: ScalingUtils.getResponsiveFontSize(11),
                            color: Colors.grey[500],
                            letterSpacing: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionLabel(String label) {
    return Padding(
      padding: EdgeInsets.only(
        left: ScalingUtils.getResponsiveDimension(4),
        bottom: ScalingUtils.getResponsiveDimension(8),
      ),
      child: Text(
        label.toUpperCase(),
        style: GoogleFonts.poppins(
          fontSize: ScalingUtils.getResponsiveFontSize(11),
          fontWeight: FontWeight.w600,
          color: Colors.grey[500],
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Widget _buildSection(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(16),
        ),
      ),
      child: Column(children: children),
    );
  }

  Widget _buildDivider() {
    return Padding(
      padding: EdgeInsets.only(left: ScalingUtils.getResponsiveDimension(60)),
      child: Divider(height: 1, color: Colors.grey[100]),
    );
  }

  Widget _buildTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Color? titleColor,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(
        ScalingUtils.getResponsiveDimension(16),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: ScalingUtils.getResponsiveDimension(16),
          vertical: ScalingUtils.getResponsiveDimension(14),
        ),
        child: Row(
          children: [
            Container(
              width: ScalingUtils.getResponsiveDimension(38),
              height: ScalingUtils.getResponsiveDimension(38),
              decoration: BoxDecoration(
                color: iconColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(
                  ScalingUtils.getResponsiveDimension(10),
                ),
              ),
              child: Icon(
                icon,
                color: iconColor,
                size: ScalingUtils.getResponsiveDimension(20),
              ),
            ),
            SizedBox(width: ScalingUtils.getResponsiveDimension(14)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(15),
                      fontWeight: FontWeight.w500,
                      color: titleColor ?? Colors.black87,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(12),
                      color: Colors.grey[500],
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: Colors.grey[400],
              size: ScalingUtils.getResponsiveDimension(20),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGuestBanner(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(20)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(16),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Limited access',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(16),
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(8)),
          Text(
            'Create a full account to manage your profile, track orders, and unlock all features.',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(13),
              color: Colors.grey[600],
            ),
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(16)),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pushNamed(context, '/signup'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFE96011),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(
                    ScalingUtils.getResponsiveDimension(12),
                  ),
                ),
                padding: EdgeInsets.symmetric(
                  vertical: ScalingUtils.getResponsiveDimension(12),
                ),
                elevation: 0,
              ),
              child: Text(
                'Create Account',
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(14),
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVerificationBanner(BuildContext context, User user) {
    return Container(
      padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(14)),
      decoration: BoxDecoration(
        color: Colors.orange[50],
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(12),
        ),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: Row(
        children: [
          Icon(
            Icons.warning_amber_rounded,
            color: Colors.orange[700],
            size: ScalingUtils.getResponsiveDimension(20),
          ),
          SizedBox(width: ScalingUtils.getResponsiveDimension(10)),
          Expanded(
            child: Text(
              'Email not verified. Check your inbox.',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(12),
                color: Colors.orange[800],
              ),
            ),
          ),
          TextButton(
            onPressed: () async {
              await user.sendEmailVerification();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Verification email sent'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: Text(
              'Resend',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(12),
                color: Colors.orange[800],
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showChangePasswordDialog(BuildContext context) {
    final emailController = TextEditingController(
      text: _auth.currentUser?.email ?? '',
    );
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Reset Password',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(17),
            fontWeight: FontWeight.w600,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'A reset link will be sent to your email address.',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(13),
                color: Colors.grey[600],
              ),
            ),
            SizedBox(height: ScalingUtils.getResponsiveDimension(12)),
            TextField(
              controller: emailController,
              keyboardType: TextInputType.emailAddress,
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(14),
              ),
              decoration: InputDecoration(
                labelText: 'Email',
                labelStyle: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(13),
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
              final email = emailController.text.trim();
              if (email.isEmpty) return;
              try {
                await _auth.sendPasswordResetEmail(email: email);
                if (ctx.mounted) {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Reset link sent to $email'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              } catch (e) {
                if (ctx.mounted) {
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
              'Send Link',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showDeleteAccountDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Delete Account',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(17),
            fontWeight: FontWeight.w600,
            color: Colors.red,
          ),
        ),
        content: Text(
          'This will permanently delete your account and all associated data. This action cannot be undone.',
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
            onPressed: () {
              Navigator.pop(ctx);
              _deleteAccount(context);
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
              'Delete',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final user = _auth.currentUser;
    if (user == null) return;
    final navigator = Navigator.of(context);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      await _firestore.collection('users').doc(user.uid).delete();
      await user.delete();
      navigator.pop();
      await _auth.signOut();
      navigator.pushNamedAndRemoveUntil('/login', (_) => false);
    } on FirebaseAuthException catch (e) {
      navigator.pop();
      if (e.code == 'requires-recent-login') {
        _showReauthDialog(context);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.message}'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      navigator.pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _showReauthDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Re-authentication Required',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(16),
            fontWeight: FontWeight.w600,
          ),
        ),
        content: Text(
          'For security, please sign in again before deleting your account.',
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
          TextButton(
            onPressed: () async {
              Navigator.of(context).popUntil((route) => route.isFirst);
              await _auth.signOut();
              Navigator.of(
                context,
              ).pushNamedAndRemoveUntil('/login', (_) => false);
            },
            child: Text(
              'Sign In Again',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(14),
                color: Colors.red,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
