import 'package:firebase_auth/firebase_auth.dart';

class AuthService {
  static final FirebaseAuth _auth = FirebaseAuth.instance;

  static Future<void> signOut() async {
    await _auth.signOut();
  }

  static Future<bool> isUserAuthenticated() async {
    final user = _auth.currentUser;
    return user != null && !user.isAnonymous;
  }
}
