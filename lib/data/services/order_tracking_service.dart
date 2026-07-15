import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:packed42/core/logger.dart';

class OrderTrackingService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static Future<int> getMonthlyOrderCount(String userId) async {
    try {
      final now = DateTime.now();
      final firstDayOfMonth = DateTime(now.year, now.month, 1);
      final lastDayOfMonth = DateTime(now.year, now.month + 1, 0);

      final ordersSnapshot = await _firestore
          .collection('users')
          .doc(userId)
          .collection('orders')
          .where(
            'date',
            isGreaterThanOrEqualTo: firstDayOfMonth.toIso8601String(),
          )
          .where('date', isLessThanOrEqualTo: lastDayOfMonth.toIso8601String())
          .get();

      return ordersSnapshot.docs.length;
    } catch (e) {
      appLogger.e('Error getting monthly orders: $e');
      return 0;
    }
  }

  static Future<Map<String, dynamic>> getTodayNutritionData(
    String userId,
  ) async {
    try {
      final now = DateTime.now();
      final today =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

      final nutritionDoc = await _firestore
          .collection('users')
          .doc(userId)
          .collection('nutritionLog')
          .doc(today)
          .get();

      if (nutritionDoc.exists) {
        return nutritionDoc.data() ?? {};
      }

      return {
        'caloriesConsumed': 0,
        'proteinConsumed': 0,
        'carbsConsumed': 0,
        'fatsConsumed': 0,
      };
    } catch (e) {
      appLogger.e('Error getting nutrition data: $e');
      return {
        'caloriesConsumed': 0,
        'proteinConsumed': 0,
        'carbsConsumed': 0,
        'fatsConsumed': 0,
      };
    }
  }
}
