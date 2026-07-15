import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../scaling_utils.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:email_validator/email_validator.dart';

class PersonalInfoPage extends StatefulWidget {
  final Function(String)? onNameUpdated;

  const PersonalInfoPage({super.key, this.onNameUpdated});

  @override
  State<PersonalInfoPage> createState() => _PersonalInfoPageState();
}

class _PersonalInfoPageState extends State<PersonalInfoPage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  late TextEditingController _emailController;
  late TextEditingController _realNameController;
  late TextEditingController _usernameController;

  bool _isLoading = true;
  bool _isSaving = false;
  bool _usernameTaken = false;
  bool _isCheckingUsername = false;
  String _originalUsername = '';
  String _originalEmail = '';
  String _originalRealName = '';

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController();
    _realNameController = TextEditingController();
    _usernameController = TextEditingController();
    _loadUserData();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _realNameController.dispose();
    _usernameController.dispose();
    super.dispose();
  }

  Future<void> _loadUserData() async {
    final user = _auth.currentUser;
    if (user == null) {
      if (mounted) Navigator.pop(context);
      return;
    }
    try {
      final doc = await _firestore.collection('users').doc(user.uid).get();
      if (doc.exists) {
        final data = doc.data()!;
        setState(() {
          _emailController.text = user.email ?? '';
          _realNameController.text = data['realName'] ?? '';
          _usernameController.text = data['username'] ?? '';
          _originalEmail = user.email ?? '';
          _originalRealName = data['realName'] ?? '';
          _originalUsername = data['username'] ?? '';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Error loading data: $e'),
              behavior: SnackBarBehavior.floating),
        );
        Navigator.pop(context);
      }
    }
  }

  Future<void> _checkUsernameAvailability(String username) async {
    if (username.isEmpty || username == _originalUsername) {
      setState(() {
        _usernameTaken = false;
        _isCheckingUsername = false;
      });
      return;
    }
    setState(() => _isCheckingUsername = true);
    try {
      final q = await _firestore
          .collection('users')
          .where('username', isEqualTo: username.toLowerCase())
          .limit(1)
          .get();
      setState(() {
        _usernameTaken = q.docs.isNotEmpty;
        _isCheckingUsername = false;
      });
    } catch (_) {
      setState(() => _isCheckingUsername = false);
    }
  }

  bool get _hasChanges =>
      _emailController.text.trim() != _originalEmail ||
      _realNameController.text.trim() != _originalRealName ||
      _usernameController.text.trim() != _originalUsername;

  bool get _canSave =>
      _hasChanges &&
      !_isSaving &&
      !_isCheckingUsername &&
      !_usernameTaken;

  Future<void> _saveChanges() async {
    final user = _auth.currentUser;
    if (user == null) return;

    final newEmail = _emailController.text.trim();
    final newRealName = _realNameController.text.trim();
    final newUsername = _usernameController.text.trim();

    if (newEmail.isEmpty || newRealName.isEmpty || newUsername.isEmpty) {
      _snack('Please fill in all fields');
      return;
    }
    if (!EmailValidator.validate(newEmail)) {
      _snack('Please enter a valid email address');
      return;
    }
    if (_usernameTaken) {
      _snack('Username is already taken');
      return;
    }
    if (newRealName.length > 100) {
      _snack('Name must be 100 characters or less');
      return;
    }
    if (newUsername.length > 50) {
      _snack('Username must be 50 characters or less');
      return;
    }
    if (newUsername.length < 3) {
      _snack('Username must be at least 3 characters');
      return;
    }

    setState(() => _isSaving = true);

    try {
      bool emailChanged = false;
      if (newEmail != _originalEmail) {
        await user.verifyBeforeUpdateEmail(newEmail);
        emailChanged = true;
        _snack(
            'Verification email sent — confirm your new address to complete the change.',
            duration: 5);
      }

      final updateData = <String, dynamic>{
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (newRealName != _originalRealName) updateData['realName'] = newRealName;
      if (newUsername != _originalUsername) {
        updateData['username'] = newUsername.toLowerCase();
      }

      if (updateData.length > 1) {
        await _firestore.collection('users').doc(user.uid).update(updateData);
      }

      setState(() {
        _originalEmail = newEmail;
        _originalRealName = newRealName;
        _originalUsername = newUsername;
      });

      if (mounted) {
        widget.onNameUpdated?.call(newRealName);
        if (!emailChanged) {
          _snack('Profile updated');
          Navigator.pop(context, newRealName);
        } else {
          Future.delayed(const Duration(seconds: 2), () {
            if (mounted) Navigator.pop(context, newRealName);
          });
        }
      }
    } on FirebaseAuthException catch (e) {
      if (e.code == 'requires-recent-login') {
        _showReauthDialog();
      } else {
        _snack('Error: ${e.message}');
      }
    } catch (e) {
      _snack('Error: $e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _snack(String msg, {int duration = 3}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: duration),
      ),
    );
  }

  void _showReauthDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Sign in again',
            style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(16),
                fontWeight: FontWeight.w600)),
        content: Text(
            'For security, please sign in again to update your email address.',
            style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(13))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('Cancel',
                  style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(14)))),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await _auth.signOut();
              if (mounted) {
                Navigator.of(context)
                    .pushNamedAndRemoveUntil('/login', (_) => false);
              }
            },
            child: Text('Sign In Again',
                style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(14),
                    color: const Color(0xFFE96011))),
          ),
        ],
      ),
    );
  }

  String get _initials {
    final name = _realNameController.text.trim().isNotEmpty
        ? _realNameController.text.trim()
        : _usernameController.text.trim();
    if (name.isEmpty) return '?';
    return name
        .split(' ')
        .map((w) => w.isNotEmpty ? w[0] : '')
        .take(2)
        .join()
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    ScalingUtils.initializeWithContext(context);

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
          'Personal Information',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            fontSize: ScalingUtils.getResponsiveFontSize(18),
            color: Colors.black,
          ),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: EdgeInsets.symmetric(
                horizontal: ScalingUtils.getResponsiveDimension(20),
                vertical: ScalingUtils.getResponsiveDimension(12),
              ),
              children: [
                // ── Avatar header ─────────────────────────────────────────
                Center(
                  child: Column(
                    children: [
                      Container(
                        width: ScalingUtils.getResponsiveDimension(80),
                        height: ScalingUtils.getResponsiveDimension(80),
                        decoration: const BoxDecoration(
                          color: Color(0xFFE96011),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          _initials,
                          style: GoogleFonts.poppins(
                            fontSize: ScalingUtils.getResponsiveFontSize(28),
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      SizedBox(
                          height: ScalingUtils.getResponsiveDimension(8)),
                      Text(
                        'Edit your profile details',
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(13),
                          color: Colors.grey[500],
                        ),
                      ),
                    ],
                  ),
                ),

                SizedBox(height: ScalingUtils.getResponsiveDimension(24)),

                // ── Fields section ────────────────────────────────────────
                _buildSectionLabel('Profile Details'),
                _buildFieldsCard(),

                SizedBox(height: ScalingUtils.getResponsiveDimension(12)),

                // ── Email note ────────────────────────────────────────────
                _buildInfoNote(
                  icon: Icons.mail_outline,
                  text:
                      'Changing your email will send a verification link to the new address. The change takes effect after you confirm it.',
                ),

                SizedBox(height: ScalingUtils.getResponsiveDimension(12)),

                // ── Username guidelines ───────────────────────────────────
                _buildInfoNote(
                  icon: Icons.alternate_email,
                  text:
                      'Username must be 3–50 characters. Letters, numbers and underscores only. Must be unique.',
                ),

                SizedBox(height: ScalingUtils.getResponsiveDimension(28)),

                // ── Save button ───────────────────────────────────────────
                SizedBox(
                  width: double.infinity,
                  child: AnimatedOpacity(
                    opacity: _canSave ? 1.0 : 0.4,
                    duration: const Duration(milliseconds: 200),
                    child: ElevatedButton(
                      onPressed: _canSave ? _saveChanges : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFE96011),
                        disabledBackgroundColor: const Color(0xFFE96011),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: EdgeInsets.symmetric(
                            vertical:
                                ScalingUtils.getResponsiveDimension(14)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                              ScalingUtils.getResponsiveDimension(14)),
                        ),
                      ),
                      child: _isSaving
                          ? SizedBox(
                              width: ScalingUtils.getResponsiveDimension(20),
                              height:
                                  ScalingUtils.getResponsiveDimension(20),
                              child: const CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : Text(
                              'Save Changes',
                              style: GoogleFonts.poppins(
                                fontSize:
                                    ScalingUtils.getResponsiveFontSize(15),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),
                ),

                SizedBox(height: ScalingUtils.getResponsiveDimension(40)),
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

  Widget _buildFieldsCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius:
            BorderRadius.circular(ScalingUtils.getResponsiveDimension(16)),
      ),
      child: Column(
        children: [
          _buildField(
            icon: Icons.person_outline,
            label: 'Full Name',
            controller: _realNameController,
            keyboardType: TextInputType.name,
            textCapitalization: TextCapitalization.words,
          ),
          _buildDivider(),
          _buildUsernameFieldInCard(),
          _buildDivider(),
          _buildField(
            icon: Icons.email_outlined,
            label: 'Email Address',
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            trailingIcon: _emailController.text.trim() == _originalEmail
                ? null
                : const Icon(Icons.warning_amber_outlined,
                    color: Colors.orange, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _buildDivider() {
    return Padding(
      padding: EdgeInsets.only(left: ScalingUtils.getResponsiveDimension(56)),
      child: Divider(height: 1, color: Colors.grey[100]),
    );
  }

  Widget _buildField({
    required IconData icon,
    required String label,
    required TextEditingController controller,
    TextInputType? keyboardType,
    TextCapitalization textCapitalization = TextCapitalization.none,
    Widget? trailingIcon,
  }) {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: ScalingUtils.getResponsiveDimension(16),
        vertical: ScalingUtils.getResponsiveDimension(4),
      ),
      child: Row(
        children: [
          Container(
            width: ScalingUtils.getResponsiveDimension(36),
            height: ScalingUtils.getResponsiveDimension(36),
            decoration: BoxDecoration(
              color: const Color(0xFFE96011).withOpacity(0.08),
              borderRadius:
                  BorderRadius.circular(ScalingUtils.getResponsiveDimension(10)),
            ),
            child: Icon(icon,
                color: const Color(0xFFE96011),
                size: ScalingUtils.getResponsiveDimension(18)),
          ),
          SizedBox(width: ScalingUtils.getResponsiveDimension(12)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(11),
                    color: Colors.grey[500],
                    fontWeight: FontWeight.w500,
                  ),
                ),
                TextField(
                  controller: controller,
                  keyboardType: keyboardType,
                  textCapitalization: textCapitalization,
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(14),
                    fontWeight: FontWeight.w500,
                    color: Colors.black87,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    counterText: '',
                    suffixIcon: trailingIcon,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUsernameFieldInCard() {
    Widget? trailing;
    if (_isCheckingUsername) {
      trailing = Padding(
        padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(10)),
        child: SizedBox(
          width: ScalingUtils.getResponsiveDimension(16),
          height: ScalingUtils.getResponsiveDimension(16),
          child: CircularProgressIndicator(
              strokeWidth: 2, color: Colors.grey[500]),
        ),
      );
    } else if (_usernameTaken) {
      trailing = const Icon(Icons.cancel_outlined, color: Colors.red, size: 18);
    } else if (_usernameController.text.isNotEmpty &&
        _usernameController.text.trim() != _originalUsername) {
      trailing =
          const Icon(Icons.check_circle_outline, color: Colors.green, size: 18);
    }

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: ScalingUtils.getResponsiveDimension(16),
        vertical: ScalingUtils.getResponsiveDimension(4),
      ),
      child: Row(
        children: [
          Container(
            width: ScalingUtils.getResponsiveDimension(36),
            height: ScalingUtils.getResponsiveDimension(36),
            decoration: BoxDecoration(
              color: (_usernameTaken ? Colors.red : const Color(0xFFE96011))
                  .withOpacity(0.08),
              borderRadius:
                  BorderRadius.circular(ScalingUtils.getResponsiveDimension(10)),
            ),
            child: Icon(Icons.alternate_email,
                color:
                    _usernameTaken ? Colors.red : const Color(0xFFE96011),
                size: ScalingUtils.getResponsiveDimension(18)),
          ),
          SizedBox(width: ScalingUtils.getResponsiveDimension(12)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _usernameTaken
                      ? 'Username — already taken'
                      : 'Username',
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(11),
                    color: _usernameTaken ? Colors.red : Colors.grey[500],
                    fontWeight: FontWeight.w500,
                  ),
                ),
                TextField(
                  controller: _usernameController,
                  maxLength: 50,
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(14),
                    fontWeight: FontWeight.w500,
                    color: _usernameTaken ? Colors.red : Colors.black87,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    counterText: '',
                    suffixIcon: trailing,
                  ),
                  onChanged: (val) {
                    setState(() {});
                    Future.delayed(const Duration(milliseconds: 500), () {
                      if (mounted && val == _usernameController.text.trim()) {
                        _checkUsernameAvailability(val);
                      }
                    });
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoNote({required IconData icon, required String text}) {
    return Container(
      padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(12)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius:
            BorderRadius.circular(ScalingUtils.getResponsiveDimension(12)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon,
              size: ScalingUtils.getResponsiveDimension(16),
              color: Colors.grey[400]),
          SizedBox(width: ScalingUtils.getResponsiveDimension(10)),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(12),
                color: Colors.grey[500],
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
