import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:packed42/core/logger.dart';

/// Manages nutrition goals and consumed macros for the current user.
///
/// ✅ FIX: This class no longer calls [FirebaseAuth.signInAnonymously()].
/// Auth is managed exclusively in main.dart. This provider reads the current
/// user via [FirebaseAuth.instance.currentUser] read-only, without mutating
/// auth state.
class NutritionStateManager extends ChangeNotifier {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  String? _userId;

  double calorieGoal = 0;
  double proteinGoal = 0;
  double carbGoal = 0;
  double fatGoal = 0;
  bool goalsSet = false;
  double userHeight = 0.0; // in meters
  double userWeight = 0.0; // in kg
  double bmi = 0.0;
  double caloriesConsumed = 0;
  double proteinConsumed = 0;
  double carbsConsumed = 0;
  double fatsConsumed = 0;

  NutritionStateManager() {
    // ✅ FIX: Read current user only — do NOT call signInAnonymously().
    // Auth is managed externally in main.dart.
    final user = FirebaseAuth.instance.currentUser;
    _userId = user?.uid;
    if (_userId != null) {
      loadPrefs();
    }
  }

  /// Update the user ID when auth state changes (e.g. after sign-in).
  void onAuthStateChanged(String? userId) {
    _userId = userId;
    if (_userId != null) {
      loadPrefs();
    } else {
      _resetToDefaults();
    }
  }

  void _resetToDefaults() {
    calorieGoal = 0;
    proteinGoal = 0;
    carbGoal = 0;
    fatGoal = 0;
    goalsSet = false;
    userHeight = 0.0;
    userWeight = 0.0;
    bmi = 0.0;
    caloriesConsumed = 0;
    proteinConsumed = 0;
    carbsConsumed = 0;
    fatsConsumed = 0;
    notifyListeners();
  }

  Future<void> loadPrefs() async {
    if (_userId == null) return;
    try {
      final doc = await _firestore.collection('users').doc(_userId).get();
      if (doc.exists) {
        final data = doc.data()!;
        calorieGoal = (data['calorieGoal'] as num?)?.toDouble() ?? 0;
        proteinGoal = (data['proteinGoal'] as num?)?.toDouble() ?? 0;
        carbGoal = (data['carbGoal'] as num?)?.toDouble() ?? 0;
        fatGoal = (data['fatGoal'] as num?)?.toDouble() ?? 0;
        userHeight = (data['height'] as num?)?.toDouble() ?? 0.0;
        userWeight = (data['weight'] as num?)?.toDouble() ?? 0.0;
        goalsSet = data['goalsSet'] as bool? ?? false;
        caloriesConsumed = (data['caloriesConsumed'] as num?)?.toDouble() ?? 0;
        proteinConsumed = (data['proteinConsumed'] as num?)?.toDouble() ?? 0;
        carbsConsumed = (data['carbsConsumed'] as num?)?.toDouble() ?? 0;
        fatsConsumed = (data['fatsConsumed'] as num?)?.toDouble() ?? 0;
      }
      notifyListeners();
    } catch (e) {
      appLogger.e('Error loading nutrition prefs from Firestore: $e');
    }
  }
}
