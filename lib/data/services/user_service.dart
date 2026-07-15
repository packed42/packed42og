import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';
import 'package:packed42/core/logger.dart';
import 'dart:math';

final _uuid = Uuid();

class UserService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static String _cleanUsername(String username) {
    return username
        .toLowerCase()
        .replaceAll(RegExp(r'[\/\\]'), '_')
        .replaceAll(RegExp(r'[^a-z0-9_-]'), '')
        .trim();
  }

  static Future<Map<String, dynamic>> createGuestUser() async {
    try {
      final guestNumber = DateTime.now().millisecondsSinceEpoch % 10000;
      final guestUsername = 'guest_$guestNumber';
      final guestUid = 'guest_${_uuid.v4()}';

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
      appLogger.i('Guest user document created with ID: $guestUid');
      return userData;
    } catch (e) {
      appLogger.e('Error creating guest user document: $e');
      rethrow;
    }
  }

  static Future<void> createUserDocument({
    required String uid,
    required String username,
    required String email,
    bool isGuest = false,
    bool isAdmin = false,
  }) async {
    try {
      final userData = {
        'uid': uid,
        'username': username,
        'email': email,
        'isGuest': isGuest,
        'isAdmin': isAdmin,
        'friendCode': _generateFriendCode(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'lastActive': FieldValue.serverTimestamp(),
      };
      await _firestore.collection('users').doc(uid).set(userData);
      appLogger.i('User document created with ID: $uid');
    } catch (e) {
      appLogger.e('Error creating user document: $e');
      rethrow;
    }
  }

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

  static Future<Map<String, dynamic>?> getUserData(String uid) async {
    try {
      final docSnapshot = await _firestore.collection('users').doc(uid).get();
      return docSnapshot.data();
    } catch (e) {
      appLogger.e('Error fetching user data by UID: $e');
      return null;
    }
  }

  static Future<void> updateLastLogin(String uid) async {
    try {
      await _firestore.collection('users').doc(uid).update({
        'lastLogin': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      appLogger.e('Error updating last login: $e');
      rethrow;
    }
  }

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
      appLogger.e('Error fetching user data by username: $e');
      return null;
    }
  }

  static Future<void> updateUserProfile(
    String uid,
    Map<String, dynamic> updates,
  ) async {
    try {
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
      appLogger.e('Error updating user profile: $e');
      rethrow;
    }
  }

  static Future<bool> isGuestUser(String uid) async {
    try {
      final userData = await getUserData(uid);
      return userData?['isGuest'] ?? false;
    } catch (e) {
      appLogger.e('Error checking user status: $e');
      return true;
    }
  }

  static Future<String?> getDisplayName(String uid) async {
    try {
      final userData = await getUserData(uid);
      return userData?['username'] ?? userData?['name'] ?? 'Guest User';
    } catch (e) {
      appLogger.e('Error getting display name: $e');
      return 'Guest User';
    }
  }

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
      appLogger.e('Error checking username existence: $e');
      return false;
    }
  }
}
