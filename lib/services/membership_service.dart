import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:packed42/core/logger.dart';

class MembershipService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static final FirebaseAuth _auth = FirebaseAuth.instance;

  // Membership tiers
  static const String standardTier = 'standard';
  static const String premiumTier = 'premium';

  // Order target for premium membership
  static const int orderTarget = 20;

  // Create a membership document for a new user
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

  // Get user's membership status
  static Future<Map<String, dynamic>?> getMembershipStatus(
    String userId,
  ) async {
    try {
      final doc = await _firestore.collection('memberships').doc(userId).get();
      if (doc.exists) {
        return doc.data();
      }
      return null;
    } catch (e) {
      appLogger.e('Error getting membership status: $e');
      return null;
    }
  }

  // Update membership status based on orders
  static Future<void> updateMembershipStatus(
    String userId,
    int ordersThisMonth,
  ) async {
    try {
      final userDoc = await _firestore.collection('users').doc(userId).get();
      final hasPremium = userDoc.data()?['hasPremium'] ?? false;

      // If user already has premium, no need to update
      if (hasPremium) return;

      // Determine new tier based on orders
      final newTier = ordersThisMonth >= orderTarget
          ? premiumTier
          : standardTier;

      // Update membership document
      await _firestore.collection('memberships').doc(userId).update({
        'tier': newTier,
        'ordersThisMonth': ordersThisMonth,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      // Also update the user document if they qualify for premium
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

  // Get current user's membership status
  static Future<Map<String, dynamic>?> getCurrentUserMembership() async {
    final user = _auth.currentUser;
    if (user == null) return null;

    return await getMembershipStatus(user.uid);
  }

  // Check if user has premium membership
  static Future<bool> hasPremiumMembership(String userId) async {
    try {
      final membership = await getMembershipStatus(userId);
      return membership != null && membership['tier'] == premiumTier;
    } catch (e) {
      appLogger.e('Error checking premium membership: $e');
      return false;
    }
  }

  // Reset monthly orders count (to be called by a scheduled cloud function)
  static Future<void> resetMonthlyOrders() async {
    try {
      // This should ideally be a cloud function that runs monthly
      // For client-side implementation, we'll just update all documents
      final querySnapshot = await _firestore.collection('memberships').get();

      for (final doc in querySnapshot.docs) {
        await doc.reference.update({
          'ordersThisMonth': 0,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (e) {
      appLogger.e('Error resetting monthly orders: $e');
      rethrow;
    }
  }
}
