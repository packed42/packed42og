import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:packed42/core/logger.dart';

class MembershipService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static final FirebaseAuth _auth = FirebaseAuth.instance;

  static const String standardTier = 'standard';
  static const String premiumTier = 'premium';
  static const int orderTarget = 20;

  static Future<void> createMembershipDocument(
    String userId, {
    String username = '',
  }) async {
    try {
      await _firestore.collection('memberships').doc(userId).set({
        'userId': userId,
        'username': username,
        'tier': standardTier,
        'ordersThisMonth': 0,
        'orderTarget': orderTarget,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      appLogger.e('Error creating membership document: $e');
      rethrow;
    }
  }

  static Future<Map<String, dynamic>?> getMembershipStatus(
    String userId,
  ) async {
    try {
      final doc = await _firestore.collection('memberships').doc(userId).get();
      return doc.exists ? doc.data() : null;
    } catch (e) {
      appLogger.e('Error getting membership status: $e');
      return null;
    }
  }

  static Future<void> updateMembershipStatus(
    String userId,
    int ordersThisMonth,
  ) async {
    try {
      final userDoc = await _firestore.collection('users').doc(userId).get();
      final hasPremium = userDoc.data()?['hasPremium'] ?? false;
      if (hasPremium) return;

      final newTier =
          ordersThisMonth >= orderTarget ? premiumTier : standardTier;

      await _firestore.collection('memberships').doc(userId).update({
        'tier': newTier,
        'ordersThisMonth': ordersThisMonth,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (newTier == premiumTier) {
        await _firestore.collection('users').doc(userId).update({
          'hasPremium': true,
          'premiumSince': FieldValue.serverTimestamp(),
        });
      }
    } catch (e) {
      appLogger.e('Error updating membership status: $e');
      rethrow;
    }
  }

  static Future<Map<String, dynamic>?> getCurrentUserMembership() async {
    final user = _auth.currentUser;
    if (user == null) return null;
    return getMembershipStatus(user.uid);
  }

  static Future<bool> hasPremiumMembership(String userId) async {
    try {
      final membership = await getMembershipStatus(userId);
      return membership != null && membership['tier'] == premiumTier;
    } catch (e) {
      appLogger.e('Error checking premium membership: $e');
      return false;
    }
  }
}
