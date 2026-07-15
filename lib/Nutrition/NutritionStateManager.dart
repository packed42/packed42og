// ignore_for_file: file_names

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    _initializeAuth();

    // Enable Firestore emulator for local testing (comment out for production)
  }

  Future<void> _initializeAuth() async {
    try {
      // Check if we already have a user
      if (FirebaseAuth.instance.currentUser == null) {
        // Try to get previous anonymous user first
        final prefs = await SharedPreferences.getInstance();
        final anonymousUser = prefs.getString('anonymousUserId');
        // You need to store anonymous user ID somewhere
        if (anonymousUser != null) {
          // Try to sign in with stored anonymous credentials
        } else {
          await FirebaseAuth.instance.signInAnonymously();
        }
      }
      _userId = FirebaseAuth.instance.currentUser?.uid;
      await loadPrefs();
    } catch (e) {
      debugPrint("Error initializing authentication: $e");
    }
  }

  Future<void> loadPrefs() async {
    try {
      final doc = await _firestore.collection('users').doc(_userId).get();
      if (doc.exists) {
        final data = doc.data()!;
        calorieGoal = data['calorieGoal'] ?? 0;
        proteinGoal = data['proteinGoal'] ?? 0;
        carbGoal = data['carbGoal'] ?? 0;
        fatGoal = data['fatGoal'] ?? 0;
        userHeight = data['height']?.toDouble() ?? 0.0;
        userWeight = data['weight']?.toDouble() ?? 0.0;
        goalsSet = data['goalsSet'] ?? false;
        caloriesConsumed = data['caloriesConsumed']?.toInt() ?? 0;
        proteinConsumed = data['proteinConsumed']?.toInt() ?? 0;
        carbsConsumed = data['carbsConsumed']?.toInt() ?? 0;
        fatsConsumed = data['fatsConsumed']?.toInt() ?? 0;
      }
      notifyListeners();
    } catch (e) {
      debugPrint("Error loading from Firestore: $e");
    }
  }
}
