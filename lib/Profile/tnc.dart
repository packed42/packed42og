import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../scaling_utils.dart';

class SettingsPage extends StatefulWidget {
  final String bruneiTimeString;
  final Color backgroundColor;

  const SettingsPage({
    super.key,
    required this.bruneiTimeString,
    required this.backgroundColor,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _isAgreed = false;
  bool _isLoading = true;
  bool _hasUserAgreed = false;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final User? _user = FirebaseAuth.instance.currentUser;

  @override
  void initState() {
    super.initState();
    _checkUserAgreementStatus();
  }

  Future<void> _checkUserAgreementStatus() async {
    if (_user == null) return;

    try {
      final doc = await _firestore.collection('users').doc(_user.uid).get();
      if (doc.exists) {
        final data = doc.data();
        setState(() {
          _hasUserAgreed = data?['termsAgreed'] ?? false;
          _isAgreed = _hasUserAgreed;
          _isLoading = false;
        });
      } else {
        setState(() {
          _isLoading = false;
        });
      }
    } catch (e) {
      print('Error checking agreement status: $e');
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _updateUserAgreement() async {
    if (_user == null) return;

    setState(() {
      _isLoading = true;
    });

    try {
      await _firestore.collection('users').doc(_user.uid).set({
        'termsAgreed': true,
        'termsAgreedAt': FieldValue.serverTimestamp(),
        'email': _user.email,
        'lastUpdated': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      setState(() {
        _hasUserAgreed = true;
        _isAgreed = true;
        _isLoading = false;
      });

      _showConfirmationDialog(context);
    } catch (e) {
      print('Error updating agreement: $e');
      setState(() {
        _isLoading = false;
      });
      _showErrorDialog(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    ScalingUtils.initializeWithContext(context);

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF5F5F5),
        title: Text(
          'Terms & Conditions',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            fontSize: ScalingUtils.getResponsiveFontSize(18),
          ),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(20)),
              children: [
                _buildHeaderSection(),
                SizedBox(height: ScalingUtils.getResponsiveDimension(24)),

                _buildDataSection(
                  'Location Data',
                  'Our app collects and processes your location data to provide location-based services, navigation assistance, and personalized recommendations. Your location is tracked only when the app is in use and you can disable location services through your device settings.',
                  Icons.location_on,
                ),

                SizedBox(height: ScalingUtils.getResponsiveDimension(20)),

                _buildDataSection(
                  'Personal Information',
                  'We collect personal profile information including your name, email address, and contact details to create and manage your account, provide personalized services, and communicate important updates. This information is stored securely and never shared with third parties without your explicit consent.',
                  Icons.person,
                ),

                SizedBox(height: ScalingUtils.getResponsiveDimension(20)),

                _buildDataSection(
                  'Payment Information',
                  'For processing transactions, we collect and securely store payment method details. All payment data is encrypted and processed through certified payment gateways. We do not store complete payment card information on our servers.',
                  Icons.payment,
                ),

                SizedBox(height: ScalingUtils.getResponsiveDimension(20)),

                _buildDataSection(
                  'Usage Analytics',
                  'We collect anonymous usage data to improve app performance, understand user behavior, and enhance your experience. This includes app interaction patterns, feature usage, and performance metrics.',
                  Icons.analytics,
                ),

                SizedBox(height: ScalingUtils.getResponsiveDimension(32)),

                _buildConsentSection(),

                SizedBox(height: ScalingUtils.getResponsiveDimension(32)),

                _buildAgreementSection(),
              ],
            ),
    );
  }

  Widget _buildHeaderSection() {
    return Card(
      elevation: 2,
      child: Padding(
        padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(20)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Data Collection & Usage Policy',
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(18),
                    fontWeight: FontWeight.w600,
                    color: Colors.blue[700],
                  ),
                ),
                if (_hasUserAgreed) ...[
                  SizedBox(width: ScalingUtils.getResponsiveDimension(8)),
                  Icon(
                    Icons.verified,
                    color: Colors.green,
                    size: ScalingUtils.getResponsiveDimension(20),
                  ),
                  SizedBox(width: ScalingUtils.getResponsiveDimension(4)),
                  Text(
                    'Agreed',
                    style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(12),
                      color: Colors.green,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
            SizedBox(height: ScalingUtils.getResponsiveDimension(12)),
            Text(
              'Last Updated: ${DateTime.now().toString().split(' ')[0]}',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(12),
                color: Colors.grey[600],
              ),
            ),
            SizedBox(height: ScalingUtils.getResponsiveDimension(16)),
            Text(
              'By using our application, you agree to the following terms regarding data collection, storage, and usage. Please read this carefully to understand how we handle your information.',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(14),
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDataSection(String title, String description, IconData icon) {
    return Card(
      elevation: 1,
      child: Padding(
        padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              icon,
              color: Colors.blue,
              size: ScalingUtils.getResponsiveDimension(24),
            ),
            SizedBox(width: ScalingUtils.getResponsiveDimension(16)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600,
                      fontSize: ScalingUtils.getResponsiveFontSize(16),
                    ),
                  ),
                  SizedBox(height: ScalingUtils.getResponsiveDimension(8)),
                  Text(
                    description,
                    style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(13),
                      height: 1.4,
                      color: Colors.grey[700],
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

  Widget _buildConsentSection() {
    return Card(
      elevation: 2,
      child: Padding(
        padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(20)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Your Rights & Controls',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(16),
                fontWeight: FontWeight.w600,
                color: Colors.blue[700],
              ),
            ),
            SizedBox(height: ScalingUtils.getResponsiveDimension(16)),
            _buildRightsItem(
              'Right to Access',
              'You can request access to your personal data at any time.',
            ),
            _buildRightsItem(
              'Right to Correction',
              'You can update or correct your personal information.',
            ),
            _buildRightsItem(
              'Right to Deletion',
              'You can request deletion of your account and associated data.',
            ),
            _buildRightsItem(
              'Data Portability',
              'You can request export of your data in a readable format.',
            ),
            _buildRightsItem(
              'Consent Withdrawal',
              'You can withdraw consent for data processing at any time.',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRightsItem(String title, String description) {
    return Padding(
      padding: EdgeInsets.symmetric(
        vertical: ScalingUtils.getResponsiveDimension(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.check_circle,
            color: Colors.green,
            size: ScalingUtils.getResponsiveDimension(18),
          ),
          SizedBox(width: ScalingUtils.getResponsiveDimension(12)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w500,
                    fontSize: ScalingUtils.getResponsiveFontSize(14),
                  ),
                ),
                Text(
                  description,
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(12),
                    color: Colors.grey[600],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAgreementSection() {
    return Card(
      elevation: 2,
      child: Padding(
        padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(20)),
        child: Column(
          children: [
            Row(
              children: [
                _hasUserAgreed
                    ? Icon(
                        Icons.check_circle,
                        color: Colors.green,
                        size: ScalingUtils.getResponsiveDimension(24),
                      )
                    : Checkbox(
                        value: _isAgreed,
                        onChanged: _hasUserAgreed
                            ? null
                            : (bool? value) {
                                setState(() {
                                  _isAgreed = value ?? false;
                                });
                              },
                        activeColor: Colors.blue,
                      ),
                SizedBox(width: ScalingUtils.getResponsiveDimension(8)),
                Expanded(
                  child: Text(
                    _hasUserAgreed
                        ? 'You have agreed to the Terms & Conditions'
                        : 'I have read and agree to the Terms & Conditions',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w500,
                      fontSize: ScalingUtils.getResponsiveFontSize(14),
                      color: _hasUserAgreed ? Colors.green : Colors.black,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: ScalingUtils.getResponsiveDimension(16)),
            SizedBox(
              width: double.infinity,
              child: _hasUserAgreed
                  ? ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        padding: EdgeInsets.symmetric(
                          vertical: ScalingUtils.getResponsiveDimension(16),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            ScalingUtils.getResponsiveDimension(12),
                          ),
                        ),
                      ),
                      onPressed: null,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.verified,
                            color: Colors.white,
                            size: ScalingUtils.getResponsiveDimension(20),
                          ),
                          SizedBox(
                            width: ScalingUtils.getResponsiveDimension(8),
                          ),
                          Text(
                            'Terms Accepted',
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w600,
                              fontSize: ScalingUtils.getResponsiveFontSize(16),
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _isAgreed ? Colors.blue : Colors.grey,
                        padding: EdgeInsets.symmetric(
                          vertical: ScalingUtils.getResponsiveDimension(16),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            ScalingUtils.getResponsiveDimension(12),
                          ),
                        ),
                      ),
                      onPressed: _isAgreed && !_isLoading
                          ? () {
                              _updateUserAgreement();
                            }
                          : null,
                      child: _isLoading
                          ? SizedBox(
                              height: ScalingUtils.getResponsiveDimension(20),
                              width: ScalingUtils.getResponsiveDimension(20),
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  Colors.white,
                                ),
                              ),
                            )
                          : Text(
                              'I Understand & Agree',
                              style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w600,
                                fontSize: ScalingUtils.getResponsiveFontSize(
                                  16,
                                ),
                                color: Colors.white,
                              ),
                            ),
                    ),
            ),
            if (_hasUserAgreed) ...[
              SizedBox(height: ScalingUtils.getResponsiveDimension(12)),
              Text(
                'Agreement recorded on ${DateTime.now().toString().split(' ')[0]}',
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(12),
                  color: Colors.grey[600],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showConfirmationDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            'Terms Accepted',
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w600,
              fontSize: ScalingUtils.getResponsiveFontSize(16),
            ),
          ),
          content: Text(
            'Thank you for reviewing and accepting our Terms & Conditions. Your agreement has been recorded.',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(14),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: Text(
                'OK',
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w600,
                  fontSize: ScalingUtils.getResponsiveFontSize(14),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _showErrorDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            'Error',
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w600,
              fontSize: ScalingUtils.getResponsiveFontSize(16),
            ),
          ),
          content: Text(
            'There was an error saving your agreement. Please try again.',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(14),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: Text(
                'OK',
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w600,
                  fontSize: ScalingUtils.getResponsiveFontSize(14),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
