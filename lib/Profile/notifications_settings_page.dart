import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../scaling_utils.dart';

class NotificationsSettingsPage extends StatefulWidget {
  const NotificationsSettingsPage({super.key});

  @override
  State<NotificationsSettingsPage> createState() =>
      _NotificationsSettingsPageState();
}

class _NotificationsSettingsPageState
    extends State<NotificationsSettingsPage> {
  // Toggle states
  bool _mealReminders = true;
  bool _nutritionTips = true;
  bool _weeklyReports = false;
  bool _promotionalEmails = false;
  bool _systemUpdates = true;

  bool _isLoading = true;
  bool _usingLocalStorage = false;

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  late String _userId;

  @override
  void initState() {
    super.initState();
    _userId = _auth.currentUser?.uid ?? '';
    _initSettings();
  }

  Future<void> _initSettings() async {
    if (_userId.isEmpty) {
      await _loadLocalSettings();
      return;
    }
    try {
      await _loadFirestoreSettings();
    } catch (e) {
      await _loadLocalSettings();
    }
  }

  Future<void> _loadFirestoreSettings() async {
    final doc =
        await _firestore.collection('user_settings').doc(_userId).get();
    if (doc.exists) {
      final d = doc.data()!;
      setState(() {
        _mealReminders = d['meal_reminders'] ?? true;
        _nutritionTips = d['nutrition_tips'] ?? true;
        _weeklyReports = d['weekly_reports'] ?? false;
        _promotionalEmails = d['promotional_emails'] ?? false;
        _systemUpdates = d['system_updates'] ?? true;
        _isLoading = false;
      });
    } else {
      await _saveAllToFirestore();
      setState(() => _isLoading = false);
    }
  }

  Future<void> _loadLocalSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _mealReminders = prefs.getBool('meal_reminders') ?? true;
      _nutritionTips = prefs.getBool('nutrition_tips') ?? true;
      _weeklyReports = prefs.getBool('weekly_reports') ?? false;
      _promotionalEmails = prefs.getBool('promotional_emails') ?? false;
      _systemUpdates = prefs.getBool('system_updates') ?? true;
      _usingLocalStorage = true;
      _isLoading = false;
    });
  }

  Future<void> _saveSetting(String key, bool value) async {
    if (_userId.isNotEmpty && !_usingLocalStorage) {
      try {
        await _firestore.collection('user_settings').doc(_userId).set(
          {key: value, 'last_updated': FieldValue.serverTimestamp()},
          SetOptions(merge: true),
        );
        return;
      } catch (_) {
        setState(() => _usingLocalStorage = true);
      }
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }

  Future<void> _saveAllToFirestore() async {
    if (_userId.isEmpty) return;
    await _firestore.collection('user_settings').doc(_userId).set({
      'meal_reminders': _mealReminders,
      'nutrition_tips': _nutritionTips,
      'weekly_reports': _weeklyReports,
      'promotional_emails': _promotionalEmails,
      'system_updates': _systemUpdates,
      'last_updated': FieldValue.serverTimestamp(),
    });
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
          'Notifications',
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
                if (_usingLocalStorage) ...[
                  _buildLocalStorageBanner(),
                  SizedBox(height: ScalingUtils.getResponsiveDimension(12)),
                ],

                // ── Push section ─────────────────────────────────────────
                _buildSectionLabel('Push Notifications'),
                _buildSection([
                  _buildToggle(
                    icon: Icons.restaurant_outlined,
                    iconColor: Colors.deepOrange,
                    title: 'Meal Reminders',
                    subtitle: 'Reminders to log meals & from friends',
                    value: _mealReminders,
                    onChanged: (v) {
                      setState(() => _mealReminders = v);
                      _saveSetting('meal_reminders', v);
                    },
                  ),
                  _buildDivider(),
                  _buildToggle(
                    icon: Icons.lightbulb_outline,
                    iconColor: Colors.amber.shade700,
                    title: 'Nutrition Tips',
                    subtitle: 'Daily tips and nutrition advice',
                    value: _nutritionTips,
                    onChanged: (v) {
                      setState(() => _nutritionTips = v);
                      _saveSetting('nutrition_tips', v);
                    },
                  ),
                  _buildDivider(),
                  _buildToggle(
                    icon: Icons.bar_chart_outlined,
                    iconColor: Colors.teal,
                    title: 'Weekly Reports',
                    subtitle: 'Weekly nutrition summary digest',
                    value: _weeklyReports,
                    onChanged: (v) {
                      setState(() => _weeklyReports = v);
                      _saveSetting('weekly_reports', v);
                    },
                  ),
                ]),

                SizedBox(height: ScalingUtils.getResponsiveDimension(20)),

                // ── Email section ─────────────────────────────────────────
                _buildSectionLabel('Email Preferences'),
                _buildSection([
                  _buildToggle(
                    icon: Icons.local_offer_outlined,
                    iconColor: Colors.purple,
                    title: 'Promotions',
                    subtitle: 'Offers, discounts and special deals',
                    value: _promotionalEmails,
                    onChanged: (v) {
                      setState(() => _promotionalEmails = v);
                      _saveSetting('promotional_emails', v);
                    },
                  ),
                  _buildDivider(),
                  _buildToggle(
                    icon: Icons.system_update_outlined,
                    iconColor: Colors.blueGrey,
                    title: 'System Updates',
                    subtitle: 'App updates and new features',
                    value: _systemUpdates,
                    onChanged: (v) {
                      setState(() => _systemUpdates = v);
                      _saveSetting('system_updates', v);
                    },
                  ),
                ]),

                SizedBox(height: ScalingUtils.getResponsiveDimension(20)),

                // ── Info note ───────────────────────────────────────────
                Container(
                  padding: EdgeInsets.all(
                      ScalingUtils.getResponsiveDimension(12)),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(
                        ScalingUtils.getResponsiveDimension(12)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline,
                          size: ScalingUtils.getResponsiveDimension(16),
                          color: Colors.grey[400]),
                      SizedBox(
                          width: ScalingUtils.getResponsiveDimension(10)),
                      Expanded(
                        child: Text(
                          'Push notifications require app permissions and an active internet connection.',
                          style: GoogleFonts.poppins(
                            fontSize:
                                ScalingUtils.getResponsiveFontSize(12),
                            color: Colors.grey[500],
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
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

  Widget _buildSection(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius:
            BorderRadius.circular(ScalingUtils.getResponsiveDimension(16)),
      ),
      child: Column(children: children),
    );
  }

  Widget _buildDivider() {
    return Padding(
      padding: EdgeInsets.only(
          left: ScalingUtils.getResponsiveDimension(66)),
      child: Divider(height: 1, color: Colors.grey[100]),
    );
  }

  Widget _buildToggle({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: ScalingUtils.getResponsiveDimension(16),
        vertical: ScalingUtils.getResponsiveDimension(12),
      ),
      child: Row(
        children: [
          Container(
            width: ScalingUtils.getResponsiveDimension(38),
            height: ScalingUtils.getResponsiveDimension(38),
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.1),
              borderRadius: BorderRadius.circular(
                  ScalingUtils.getResponsiveDimension(10)),
            ),
            child: Icon(icon,
                color: iconColor,
                size: ScalingUtils.getResponsiveDimension(20)),
          ),
          SizedBox(width: ScalingUtils.getResponsiveDimension(12)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(14),
                    fontWeight: FontWeight.w500,
                    color: Colors.black87,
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
          Switch(
            value: value,
            onChanged: onChanged,
            activeColor: const Color(0xFFE96011),
          ),
        ],
      ),
    );
  }

  Widget _buildLocalStorageBanner() {
    return Container(
      padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(12)),
      decoration: BoxDecoration(
        color: Colors.orange[50],
        borderRadius:
            BorderRadius.circular(ScalingUtils.getResponsiveDimension(12)),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_off_outlined,
              color: Colors.orange[700],
              size: ScalingUtils.getResponsiveDimension(18)),
          SizedBox(width: ScalingUtils.getResponsiveDimension(10)),
          Expanded(
            child: Text(
              'Stored locally — settings won\'t sync across devices.',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(12),
                color: Colors.orange[800],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
