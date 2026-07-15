// nutrition_goal_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class NutritionGoalService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static Future<Map<String, dynamic>> getUserGoals(String userId) async {
    try {
      final doc = await _db.collection('userGoals').doc(userId).get();
      if (doc.exists) {
        return doc.data() ?? {};
      }
      return {};
    } catch (e) {
      print('Error getting user goals: $e');
      return {};
    }
  }

  static Future<void> saveUserGoals(
    String userId,
    Map<String, dynamic> goals,
  ) async {
    try {
      await _db
          .collection('userGoals')
          .doc(userId)
          .set(goals, SetOptions(merge: true));
    } catch (e) {
      print('Error saving user goals: $e');
      rethrow;
    }
  }
}
