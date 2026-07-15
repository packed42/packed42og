import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:app_links/app_links.dart';
import 'package:packed42/core/logger.dart';
import 'package:packed42/services/community_service.dart';
import 'package:packed42/signup_page.dart';

// ✅ FIX: navigatorKey is NOT declared here anymore.
// The single authoritative navigatorKey lives in main.dart and is imported
// via package reference. DeepLinkService receives it via the constructor.

class DeepLinkService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final CommunityService _communityService = CommunityService();
  late AppLinks _appLinks;
  StreamSubscription<Uri>? _linkSubscription;

  /// The navigator key to use for navigation — injected from main.dart.
  /// This avoids the duplicate GlobalKey that previously caused two separate
  /// navigators to exist in the app.
  final GlobalKey<NavigatorState> navigatorKey;

  static DeepLinkService? _instance;

  factory DeepLinkService({GlobalKey<NavigatorState>? navigatorKey}) {
    if (_instance == null) {
      assert(
        navigatorKey != null,
        'navigatorKey must be provided on first DeepLinkService() call',
      );
      _instance = DeepLinkService._internal(navigatorKey!);
    }
    return _instance!;
  }

  DeepLinkService._internal(this.navigatorKey);

  /// ✅ FIX: initializeDeepLinks is idempotent — calling it a second time
  /// after a subscription already exists is a no-op.
  Future<void> initializeDeepLinks() async {
    if (_linkSubscription != null) {
      appLogger.d('DeepLinkService already initialised — skipping');
      return;
    }
    try {
      _appLinks = AppLinks();
      final initialLink = await _appLinks.getInitialLink();
      if (initialLink != null) {
        appLogger.d('Initial app link: $initialLink');
        _handleIncomingLink(initialLink);
      }
      _linkSubscription = _appLinks.uriLinkStream.listen(
        _handleIncomingLink,
        onError: (err) => appLogger.e('Error handling app link: $err'),
      );
    } catch (e) {
      appLogger.e('Error initializing app links: $e');
    }
  }

  void dispose() {
    _linkSubscription?.cancel();
    _linkSubscription = null;
  }

  void _handleIncomingLink(Uri uri) {
    try {
      appLogger.d('Handling app link: $uri');
      if (uri.path.contains('/invite') &&
          uri.queryParameters.containsKey('code')) {
        final friendCode = uri.queryParameters['code']!;
        appLogger.d('Friend code detected: $friendCode');
        _processFriendCode(friendCode);
      }
    } catch (e) {
      appLogger.e('Error handling app link: $e');
      _showError('Failed to process link');
    }
  }

  Future<void> _processFriendCode(String code) async {
    try {
      final user = _auth.currentUser;
      if (user == null) {
        _navigateToSignupWithFriendCode(code);
      } else {
        await _processFriendCodeForLoggedInUser(code);
      }
    } catch (e) {
      appLogger.e('Error processing friend code: $e');
      _showError('Failed to process friend code');
    }
  }

  void _navigateToSignupWithFriendCode(String friendCode) {
    if (navigatorKey.currentContext != null) {
      Navigator.of(navigatorKey.currentContext!).pushReplacement(
        MaterialPageRoute(
          builder: (context) =>
              SignupPage(backgroundColor: Colors.white, friendCode: friendCode),
        ),
      );
    }
  }

  Future<void> _processFriendCodeForLoggedInUser(String code) async {
    try {
      showDialog(
        context: navigatorKey.currentContext!,
        builder: (context) => AlertDialog(
          title: const Text('Add Friend'),
          content: Text(
            'Would you like to add the user with friend code: $code?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(context);
                await _addFriendWithCode(code);
              },
              child: const Text('Add Friend'),
            ),
          ],
        ),
      );
    } catch (e) {
      appLogger.e('Error showing friend code dialog: $e');
      _showError('Failed to process friend code');
    }
  }

  Future<void> _addFriendWithCode(String code) async {
    try {
      showDialog(
        context: navigatorKey.currentContext!,
        barrierDismissible: false,
        builder: (context) => const AlertDialog(
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Adding friend...'),
            ],
          ),
        ),
      );
      await _communityService.addFriendByCode(code);
      if (navigatorKey.currentContext != null) {
        Navigator.of(navigatorKey.currentContext!).pop();
      }
      _showSuccess('Friend added successfully!');
    } catch (e) {
      if (navigatorKey.currentContext != null) {
        Navigator.of(navigatorKey.currentContext!).pop();
      }
      appLogger.e('Error adding friend with code: $e');
      _showError('Error: ${e.toString()}');
    }
  }

  String createFriendCodeLink(String code) =>
      'https://packed42.com/invite?code=$code';

  void _showSuccess(String message) {
    if (navigatorKey.currentContext != null) {
      ScaffoldMessenger.of(navigatorKey.currentContext!).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  void _showError(String message) {
    if (navigatorKey.currentContext != null) {
      ScaffoldMessenger.of(navigatorKey.currentContext!).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }
}
