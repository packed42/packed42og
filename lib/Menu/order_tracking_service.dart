import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;

class OrderTrackingService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Get monthly order count for membership progress
  static Future<int> getMonthlyOrderCount(String userId) async {
    try {
      final now = tz.TZDateTime.now(tz.getLocation('Asia/Brunei'));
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
      print('Error getting monthly orders: $e');
      return 0;
    }
  }

  // Get today's nutrition data for nutrition progress
  static Future<Map<String, dynamic>> getTodayNutritionData(
    String userId,
  ) async {
    try {
      final today = DateFormat(
        'yyyy-MM-dd',
      ).format(tz.TZDateTime.now(tz.getLocation('Asia/Brunei')));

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
      print('Error getting nutrition data: $e');
      return {
        'caloriesConsumed': 0,
        'proteinConsumed': 0,
        'carbsConsumed': 0,
        'fatsConsumed': 0,
      };
    }
  }
}
