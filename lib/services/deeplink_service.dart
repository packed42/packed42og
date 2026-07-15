import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:logger/logger.dart';
import 'package:app_links/app_links.dart';
import 'community_service.dart';
import '../signup_page.dart';

final logger = Logger();
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

class DeepLinkService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final CommunityService _communityService = CommunityService();
  late AppLinks _appLinks;
  StreamSubscription<Uri>? _linkSubscription;

  static final DeepLinkService _instance = DeepLinkService._internal();
  factory DeepLinkService() => _instance;
  DeepLinkService._internal();

  /// Initialize deep link listening with app_links
  Future<void> initializeDeepLinks() async {
    try {
      _appLinks = AppLinks();

      // Handle initial link when app is opened
      final initialLink = await _appLinks.getInitialLink();
      if (initialLink != null) {
        logger.d('Initial app link: $initialLink');
        _handleIncomingLink(initialLink);
      }

      // Listen for links while app is running
      _linkSubscription = _appLinks.uriLinkStream.listen(
        _handleIncomingLink,
        onError: (err) {
          logger.e('Error handling app link: $err');
        },
      );
    } catch (e) {
      logger.e('Error initializing app links: $e');
    }
  }

  /// Dispose the link subscription
  void dispose() {
    _linkSubscription?.cancel();
  }

  /// Handle incoming links
  void _handleIncomingLink(Uri uri) {
    try {
      logger.d('Handling app link: $uri');

      // Handle friend code links - yourdomain.com/invite?code=ABC123
      if (uri.path.contains('/invite') &&
          uri.queryParameters.containsKey('code')) {
        final friendCode = uri.queryParameters['code']!;
        logger.d('Friend code detected: $friendCode');
        _processFriendCode(friendCode);
      }

      // You can add other deep link handlers here
      // else if (uri.path.contains('/post')) {
      //   final postId = uri.queryParameters['id'];
      //   _navigateToPost(postId);
      // }
    } catch (e) {
      logger.e('Error handling app link: $e');
      _showError('Failed to process link');
    }
  }

  /// Process friend code from deep link
  Future<void> _processFriendCode(String code) async {
    try {
      final user = _auth.currentUser;

      if (user == null) {
        // User not logged in - navigate to signup with friend code
        _navigateToSignupWithFriendCode(code);
      } else {
        // User is logged in - process friend code immediately
        await _processFriendCodeForLoggedInUser(code);
      }
    } catch (e) {
      logger.e('Error processing friend code: $e');
      _showError('Failed to process friend code');
    }
  }

  /// Navigate to signup page with friend code
  void _navigateToSignupWithFriendCode(String friendCode) {
    if (navigatorKey.currentContext != null) {
      Navigator.of(navigatorKey.currentContext!).pushReplacement(
        MaterialPageRoute(
          builder: (context) {
            return SignupPage(
              backgroundColor: Colors.white,
              friendCode: friendCode, // Changed from inviteCode to friendCode
            );
          },
        ),
      );
    }
  }

  /// Process friend code for already logged in user
  Future<void> _processFriendCodeForLoggedInUser(String code) async {
    try {
      // Show confirmation dialog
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
      logger.e('Error showing friend code dialog: $e');
      _showError('Failed to process friend code');
    }
  }

  /// Add friend using the friend code
  Future<void> _addFriendWithCode(String code) async {
    try {
      // Show loading indicator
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

      // Process the friend code using the new method
      await _communityService.addFriendByCode(code);

      // Close loading dialog
      if (navigatorKey.currentContext != null) {
        Navigator.of(navigatorKey.currentContext!).pop();
      }

      _showSuccess('Friend added successfully!');
    } catch (e) {
      // Close loading dialog
      if (navigatorKey.currentContext != null) {
        Navigator.of(navigatorKey.currentContext!).pop();
      }

      logger.e('Error adding friend with code: $e');
      _showError('Error: ${e.toString()}');
    }
  }

  /// Create simple friend code link
  String createFriendCodeLink(String code) {
    // Use your actual domain here
    return 'https://packed42.com/invite?code=$code';
  }

  /// Show success message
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

  /// Show error message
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
