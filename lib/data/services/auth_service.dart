import 'package:firebase_auth/firebase_auth.dart';
import 'package:packed42/core/logger.dart';

class AuthService {
  static final FirebaseAuth _auth = FirebaseAuth.instance;

  static Future<void> signOut() async {
    await _auth.signOut();
    appLogger.i('User signed out');
  }

  static Future<bool> isUserAuthenticated() async {
    final user = _auth.currentUser;
    return user != null && !user.isAnonymous;
  }

  static bool get isGuest {
    final user = _auth.currentUser;
    return user == null || user.isAnonymous;
  }

  static String? get currentUserId => _auth.currentUser?.uid;
}
