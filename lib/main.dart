import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'firebase_options.dart';
import 'package:packed42/core/logger.dart';
import 'package:packed42/core/date_time_provider.dart';
import 'package:packed42/Menu/cart_models.dart';
import 'package:packed42/domain/models/weekly_order_model.dart';
import 'package:packed42/presentation/providers/nutrition_state_manager.dart';
import 'package:packed42/presentation/providers/refresh_service.dart';
import 'package:packed42/data/services/deeplink_service.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'welcome_page.dart';
import 'home/time_based_background.dart';
import 'dashboard_page.dart';
import 'login_page.dart';
import 'signup_page.dart';
import 'reset_password_page.dart';
import '/Profile/account_management.dart';

// ─── Globals ────────────────────────────────────────────────────────────────

/// Single authoritative navigatorKey — shared with DeepLinkService.
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

// ─── Background FCM handler (must be top-level) ─────────────────────────────

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (message.notification == null) {
    await FCMService.showCustomNotification(message);
  }
}

// ─── main() ─────────────────────────────────────────────────────────────────

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await FirebaseAppCheck.instance.activate(
    androidProvider: AndroidProvider.debug, // use .playIntegrity for production
  );
  // Print App Check token to Flutter logs so you can verify activation.
  // The debug SECRET UUID (to register in Firebase Console) appears in Android
  // logcat with tag: FirebaseAppCheckDebugProviderFactory
  // Run: adb logcat -s FirebaseAppCheckDebugProviderFactory:D
  if (kDebugMode) {
    try {
      // Do NOT force-refresh (true) here — it hits the App Check
      // debug-provider rate limit ("Too many attempts") when the app
      // restarts frequently, which causes Storage / Firestore requests
      // to fail with placeholder tokens.
      final token = await FirebaseAppCheck.instance.getToken(false);
      appLogger.i(
        '✅ App Check token obtained (debug mode active): ${token != null ? "OK" : "NULL"}',
      );
      appLogger.i(
        '📋 Register debug UUID in Firebase Console → App Check → Apps',
      );
    } catch (e) {
      appLogger.w(
        '⚠️ App Check token fetch failed — register debug UUID in Firebase Console: $e',
      );
    }
  }
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
  await FCMService.initialize();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: Color(0xFFF5F5F5),
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );

  if (kDebugMode) {
    FirebaseFunctions.instance.useFunctionsEmulator('localhost', 5001);
  }

  // ✅ FIX: Unified startup. One runApp, one provider tree, no branching.
  // Auth state is determined here and passed into DraftApp as initialUser.
  User? user = FirebaseAuth.instance.currentUser;

  if (user == null) {
    try {
      final credential = await FirebaseAuth.instance.signInAnonymously();
      user = credential.user;
      appLogger.i('Signed in anonymously: ${user?.uid}');
    } catch (e) {
      appLogger.e('Anonymous sign-in failed: $e');
    }
  } else {
    appLogger.i('User already authenticated: ${user.uid}');
  }

  final dateTimeProvider = RealDateTimeProvider()..clearOverride();
  // ✅ FIX: Pass navigatorKey to DeepLinkService on first construction
  // so it doesn't create its own duplicate GlobalKey.
  final deepLinkService = DeepLinkService(navigatorKey: navigatorKey);

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => CartModel()),
        ChangeNotifierProvider(create: (_) => WeeklyOrderModel()),
        ChangeNotifierProvider(create: (_) => NutritionStateManager()),
        ChangeNotifierProvider(create: (_) => RefreshService()),
        ChangeNotifierProvider<DateTimeProvider>(
          create: (_) => dateTimeProvider,
        ),
        Provider<DeepLinkService>(create: (_) => deepLinkService),
      ],
      child: DraftApp(
        initialUser: user,
        dateTimeProvider: dateTimeProvider,
        deepLinkService: deepLinkService,
      ),
    ),
  );
}

// ─── DraftApp ────────────────────────────────────────────────────────────────

class DraftApp extends StatefulWidget {
  final User? initialUser;
  final DateTimeProvider dateTimeProvider;
  final DeepLinkService deepLinkService;

  const DraftApp({
    super.key,
    required this.initialUser,
    required this.dateTimeProvider,
    required this.deepLinkService,
  });

  @override
  State<DraftApp> createState() => _DraftAppState();
}

class _DraftAppState extends State<DraftApp> {
  Color _backgroundColor = Colors.white;
  String _localTimeString = '';
  Timer? _timer;
  StreamSubscription<User?>? _authSub;

  @override
  void initState() {
    super.initState();
    _updateTime();
    _scheduleNextUpdate();
    // ✅ FIX: Single call to initializeDeepLinks. The method is idempotent —
    // a second call (if ever made) is a safe no-op.
    widget.deepLinkService.initializeDeepLinks();
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (mounted) {
        context.read<NutritionStateManager>().onAuthStateChanged(user?.uid);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _authSub?.cancel();
    super.dispose();
  }

  void _scheduleNextUpdate() {
    final now = DateTime.now();
    final nextMinute = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute + 1,
    );
    Future.delayed(nextMinute.difference(now), () {
      _updateTime();
      _timer = Timer.periodic(const Duration(minutes: 1), (_) => _updateTime());
    });
  }

  void _updateTime() {
    if (!mounted) return;
    final now = widget.dateTimeProvider.localNow;
    final newBg = getBackgroundColorForHour(now.hour);
    final newTs = DateFormat('yyyy-MM-dd HH:mm:ss').format(now);
    if (newBg != _backgroundColor || newTs != _localTimeString) {
      setState(() {
        _backgroundColor = newBg;
        _localTimeString = newTs;
      });
    }
  }

  /// Resolve the correct initial route based on auth state.
  String _resolveInitialRoute() {
    final user = widget.initialUser;
    if (user != null && !user.isAnonymous) return '/dashboard';
    return '/login';
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.initialUser;
    final userId = user?.uid ?? '';
    final isRegistered = user != null && !user.isAnonymous;

    return MaterialApp(
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      initialRoute: _resolveInitialRoute(),
      routes: {
        '/welcome': (context) => WelcomePage(backgroundColor: _backgroundColor),
        '/login': (context) => LoginPage(backgroundColor: _backgroundColor),
        '/signup': (context) => SignupPage(backgroundColor: _backgroundColor),
        '/reset_password': (context) => const ResetPasswordPage(),
        '/account_management': (context) => const AccountManagementPage(),
        '/dashboard': (context) => DashboardPage(
          realName: isRegistered ? (user.displayName ?? 'User') : 'Guest',
          username: isRegistered
              ? (user.email?.split('@').first ?? 'user')
              : 'guest',
          backgroundColor: _backgroundColor,
          userId: userId,
        ),
        // ✅ FIX: Added /community route — previously missing, causing FCM
        // notification taps to crash with unknown route.
        '/community': (context) => DashboardPage(
          realName: isRegistered ? (user.displayName ?? 'User') : 'Guest',
          username: isRegistered
              ? (user.email?.split('@').first ?? 'user')
              : 'guest',
          backgroundColor: _backgroundColor,
          userId: userId,
          initialIndex: 4, // Community tab
        ),
      },
      onGenerateRoute: (settings) => MaterialPageRoute(
        builder: (context) => LoginPage(backgroundColor: _backgroundColor),
      ),
    );
  }
}

// ─── FCMService ───────────────────────────────────────────────────────────────

class FCMService {
  static Future<void> initialize() async {
    try {
      await _initializeLocalNotifications();
      await _createNotificationChannel();

      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );
      appLogger.i('Notification permission: ${settings.authorizationStatus}');

      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
            alert: true,
            badge: true,
            sound: true,
          );

      _setupMessageListeners();
      await _getFCMToken();
    } catch (e) {
      appLogger.e('FCM initialization error: $e');
    }
  }

  static Future<void> _initializeLocalNotifications() async {
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const InitializationSettings settings = InitializationSettings(
      android: androidSettings,
    );
    await flutterLocalNotificationsPlugin.initialize(
      settings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        _handleNotificationTap(response.payload);
      },
    );
  }

  static Future<void> _createNotificationChannel() async {
    const AndroidNotificationChannel channel = AndroidNotificationChannel(
      'meal_reminders',
      'Meal Reminders',
      description: 'Notifications for meal reminders and food tracking',
      importance: Importance.high,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    );
    await flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(channel);
  }

  static void _setupMessageListeners() {
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      if (message.notification == null) {
        showCustomNotification(message);
      } else {
        _handleCustomMessageLogic(message.data);
      }
    });

    FirebaseMessaging.onMessageOpenedApp.listen(
      (message) => _handleNotificationData(message.data),
    );

    FirebaseMessaging.instance.getInitialMessage().then((message) {
      if (message != null) _handleNotificationData(message.data);
    });
  }

  static Future<void> _getFCMToken() async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await _sendTokenToServer(token);
      FirebaseMessaging.instance.onTokenRefresh.listen(_sendTokenToServer);
    } catch (e) {
      appLogger.e('FCM token error: $e');
    }
  }

  static Future<void> _sendTokenToServer(String token) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .update({
              'fcmTokens': FieldValue.arrayUnion([token]),
              'updatedAt': FieldValue.serverTimestamp(),
            });
      }
    } catch (e) {
      appLogger.e('Error saving FCM token: $e');
    }
  }

  static Future<void> showCustomNotification(RemoteMessage message) async {
    try {
      final data = message.data;
      if (data['type'] == 'meal_reminder') {
        final fromUserName = data['fromUserName'] ?? 'Friend';
        String title;
        String body;
        switch (data['type']) {
          case 'meal_reminder':
            title = '🍽️ Meal Time!';
            body = '$fromUserName shared their meal';
          case 'friend_request':
            title = '👋 New Friend Request';
            body = '$fromUserName wants to connect';
          case 'meal_invite':
            title = '🎉 Meal Invitation';
            body = '$fromUserName invited you to eat together';
          default:
            title = 'Meal reminder';
            body = '$fromUserName is eating now - Join them!';
        }
        await flutterLocalNotificationsPlugin.show(
          message.hashCode,
          title,
          body,
          const NotificationDetails(
            android: AndroidNotificationDetails(
              'meal_reminders',
              'Meal Reminders',
              channelDescription:
                  'Notifications for meal reminders and food tracking',
              importance: Importance.high,
              priority: Priority.high,
              playSound: true,
              enableVibration: true,
              color: Color(0xFF4CAF50),
              largeIcon: DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
              styleInformation: BigTextStyleInformation(''),
            ),
          ),
          payload: message.data.toString(),
        );
      }
    } catch (e) {
      appLogger.e('Error showing custom notification: $e');
    }
  }

  static void _handleCustomMessageLogic(Map<String, dynamic> data) {
    appLogger.d(
      'FCM message received — type: ${data['type']}, from: ${data['fromUserName']}',
    );
  }

  static void _handleNotificationTap(String? payload) {
    if (payload != null) {
      navigatorKey.currentState?.pushNamed('/dashboard');
    }
  }

  static void _handleNotificationData(Map<String, dynamic> data) {
    final type = data['type'];
    switch (type) {
      case 'friend_request':
        // ✅ FIX: /community route now exists in the route table.
        navigatorKey.currentState?.pushNamed('/community');
      default:
        navigatorKey.currentState?.pushNamed('/dashboard');
    }
  }

  static Future<void> subscribeToTopic(String topic) async {
    await FirebaseMessaging.instance.subscribeToTopic(topic);
  }

  static Future<void> unsubscribeFromTopic(String topic) async {
    await FirebaseMessaging.instance.unsubscribeFromTopic(topic);
  }
}
