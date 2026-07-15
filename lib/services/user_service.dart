import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';
import 'package:logger/logger.dart';
import 'dart:math';

final logger = Logger();
final uuid = Uuid();

class UserService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Generate the document ID format: username + unique identifier + datetime

  static String _cleanUsername(String username) {
    return username
        .toLowerCase()
        .replaceAll(RegExp(r'[\/\\]'), '_')
        .replaceAll(RegExp(r'[^a-z0-9_-]'), '')
        .trim();
  }

  // Create a guest user document
  static Future<Map<String, dynamic>> createGuestUser() async {
    try {
      final guestNumber = DateTime.now().millisecondsSinceEpoch % 10000;
      final guestUsername = 'guest_$guestNumber';
      final guestUid = 'guest_${uuid.v4()}';

      final userData = {
        'uid': guestUid,
        'username': guestUsername,
        'email': '',
        'isGuest': true,
        'isAdmin': false,
        'friendCode': _generateFriendCode(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'lastActive': FieldValue.serverTimestamp(),
      };

      await _firestore.collection('users').doc(guestUid).set(userData);
      logger.i('Guest user document created with ID: $guestUid');

      return userData;
    } catch (e) {
      logger.e('Error creating guest user document: $e');
      rethrow;
    }
  }

  // Create a regular authenticated user document
  // In user_service.dart - Update the createUserDocument method
  static Future<void> createUserDocument({
    required String uid,
    required String username,
    required String email,
    bool isGuest = false,
    bool isAdmin = false,
  }) async {
    try {
      // Generate friend code (you'll need to add this logic)
      final friendCode = _generateFriendCode();

      final userData = {
        'uid': uid,
        'username': username,
        'email': email,
        'isGuest': isGuest,
        'isAdmin': isAdmin,
        'friendCode': friendCode, // Add this field
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'lastActive': FieldValue.serverTimestamp(),
      };

      // Use UID as document ID to match CommunityService
      await _firestore.collection('users').doc(uid).set(userData);
      logger.i('User document created with ID: $uid');
    } catch (e) {
      logger.e('Error creating user document: $e');
      rethrow;
    }
  }

  // Add this method to generate friend codes
  static String _generateFriendCode() {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final random = Random();
    return String.fromCharCodes(
      Iterable.generate(
        6,
        (_) => chars.codeUnitAt(random.nextInt(chars.length)),
      ),
    );
  }

  // Update getUserData to use UID directly
  static Future<Map<String, dynamic>?> getUserData(String uid) async {
    try {
      final docSnapshot = await _firestore.collection('users').doc(uid).get();
      return docSnapshot.data();
    } catch (e) {
      logger.e('Error fetching user data by UID: $e');
      return null;
    }
  }

  // Update updateLastLogin to use UID directly
  static Future<void> updateLastLogin(String uid) async {
    try {
      await _firestore.collection('users').doc(uid).update({
        'lastLogin': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      logger.e('Error updating last login: $e');
      rethrow;
    }
  }

  // Remove the _generateUserDocId method and update other methods accordingly
  static Future<Map<String, dynamic>?> getUserDataByUsername(
    String username,
  ) async {
    try {
      final cleanUsername = _cleanUsername(username);
      final querySnapshot = await _firestore
          .collection('users')
          .where('username', isEqualTo: cleanUsername)
          .limit(1)
          .get();

      if (querySnapshot.docs.isNotEmpty) {
        return querySnapshot.docs.first.data();
      }
      return null;
    } catch (e) {
      logger.e('Error fetching user data by username: $e');
      return null;
    }
  }

  // Update updateUserProfile to use UID directly
  static Future<void> updateUserProfile(
    String uid,
    Map<String, dynamic> updates,
  ) async {
    try {
      // Remove any attempt to change protected fields
      final safeUpdates = {...updates};
      safeUpdates.remove('uid');
      safeUpdates.remove('isGuest');
      safeUpdates.remove('isAdmin');
      safeUpdates.remove('createdAt');

      await _firestore.collection('users').doc(uid).update({
        ...safeUpdates,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      logger.e('Error updating user profile: $e');
      rethrow;
    }
  }

  static Future<bool> isGuestUser(String uid) async {
    try {
      final userData = await getUserData(uid);
      return userData?['isGuest'] ?? false;
    } catch (e) {
      logger.e('Error checking user status: $e');
      return true;
    }
  }

  static Future<String?> getDisplayName(String uid) async {
    try {
      final userData = await getUserData(uid);
      return userData?['username'] ?? userData?['name'] ?? 'Guest User';
    } catch (e) {
      logger.e('Error getting display name: $e');
      return 'Guest User';
    }
  }

  // Helper method to check if a username already exists
  static Future<bool> usernameExists(String username) async {
    try {
      final cleanUsername = _cleanUsername(username);
      final querySnapshot = await _firestore
          .collection('users')
          .where('username', isEqualTo: cleanUsername)
          .limit(1)
          .get();
      return querySnapshot.docs.isNotEmpty;
    } catch (e) {
      logger.e('Error checking username existence: $e');
      return false;
    }
  }

  // Clean up old guest users (optional)
  static Future<void> cleanupOldGuestUsers({int days = 30}) async {
    try {
      final cutoffDate = DateTime.now().subtract(Duration(days: days));

      final querySnapshot = await _firestore
          .collection('users')
          .where('isGuest', isEqualTo: true)
          .where('lastLogin', isLessThan: cutoffDate.toIso8601String())
          .get();

      final batch = _firestore.batch();
      for (final doc in querySnapshot.docs) {
        batch.delete(doc.reference);
      }

      await batch.commit();
      logger.i('Cleaned up ${querySnapshot.docs.length} old guest users');
    } catch (e) {
      logger.e('Error cleaning up guest users: $e');
    }
  }
}
