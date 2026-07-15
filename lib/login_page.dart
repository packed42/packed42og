import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:logger/logger.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:packed42/welcome_page.dart';
import 'dashboard_page.dart';
import 'reset_password_page.dart';
import 'signup_page.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

final logger = Logger();

class LoginPage extends StatefulWidget {
  final Color backgroundColor;

  const LoginPage({super.key, required this.backgroundColor});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _staySignedIn = true;
  final ScrollController _scrollController = ScrollController();

  void _showErrorSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: GoogleFonts.poppins(color: Colors.white)),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 7),
        action: SnackBarAction(
          label: 'Dismiss',
          textColor: Colors.white,
          onPressed: () {
            ScaffoldMessenger.of(context).hideCurrentSnackBar();
          },
        ),
      ),
    );
  }

  void _navigateToSignup() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SignupPage(backgroundColor: Colors.transparent),
      ),
    );
  }

  Future<void> _saveFCMToken(String userId) async {
    try {
      String? token = await FirebaseMessaging.instance.getToken();
      if (token != null) {
        await _firestore.collection('users').doc(userId).update({
          'fcmToken': token,
          'fcmTokenUpdated': FieldValue.serverTimestamp(),
        });
        logger.i('FCM token saved for user: $userId');
      }
    } catch (e) {
      logger.e('Error saving FCM token: $e');
      rethrow;
    }
  }

  Future<void> _signIn() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    if (email.isEmpty || password.isEmpty) {
      _showErrorSnackBar('Please enter both email and password.');
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      if (kIsWeb) {
        await _auth.setPersistence(
          _staySignedIn ? Persistence.LOCAL : Persistence.SESSION,
        );
      }

      final userCredential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      final user = userCredential.user;
      if (user != null) {
        final userDoc = await _firestore
            .collection('users')
            .doc(user.uid)
            .get();

        if (!userDoc.exists) {
          _showErrorSnackBar('Account not found. Please create a new account.');
          await _auth.signOut();
          setState(() {
            _isLoading = false;
          });
          return;
        }
        try {
          await _saveFCMToken(user.uid);
        } catch (e) {
          logger.e('Failed to save FCM token: $e');
          // Continue with login even if FCM fails
        }
        try {
          await _firestore.collection('users').doc(user.uid).update({
            'lastLogin': FieldValue.serverTimestamp(),
            'isGuest': false,
          });
        } catch (e) {
          logger.e('Failed to update last login: $e');
          _showErrorSnackBar('Failed to update user data. Please try again.');
          setState(() {
            _isLoading = false;
          });
          return;
        }

        final username =
            userDoc.data()?['username'] ??
            user.email?.split('@').first ??
            'User';

        final realName = userDoc.data()?['realName'] ?? username;

        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (_) => DashboardPage(
                realName: realName,
                username: username,
                backgroundColor: Colors.transparent,
                userId: user.uid,
                staySignedIn: _staySignedIn,
              ),
            ),
          );
        }
      }
    } on FirebaseAuthException catch (e) {
      String errorMessage;
      switch (e.code) {
        case 'invalid-email':
          errorMessage =
              'Invalid email format. Please enter a valid email address.';
          break;
        case 'user-not-found':
          errorMessage =
              'No account found with this email. Please check your email or create a new account.';
          break;
        case 'wrong-password':
          errorMessage =
              'Incorrect password. Please try again or reset your password.';
          break;
        case 'user-disabled':
          errorMessage =
              'This account has been disabled. Please contact support.';
          break;
        case 'too-many-requests':
          errorMessage = 'Too many failed attempts. Please try again later.';
          break;
        case 'network-request-failed':
          errorMessage =
              'Network error. Please check your internet connection.';
          break;
        case 'operation-not-allowed':
          errorMessage =
              'Email/password sign-in is not enabled. Please contact support.';
          break;
        case 'invalid-credential':
          errorMessage =
              'Invalid credentials. Please check your email and password.';
          break;
        case 'account-exists-with-different-credential':
          errorMessage =
              'An account already exists with a different sign-in method.';
          break;
        case 'requires-recent-login':
          errorMessage =
              'This operation requires a recent login. Please sign in again.';
          break;
        default:
          errorMessage = 'Sign-in failed: ${e.message ?? 'Unknown error'}';
      }
      _showErrorSnackBar(errorMessage);
      logger.e('Firebase Auth Error: ${e.code} - ${e.message}');
    } catch (e) {
      _showErrorSnackBar('An unexpected error occurred: ${e.toString()}');
      logger.e('Unexpected login error: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _navigateToResetPassword() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ResetPasswordPage()),
    );
  }

  void _continueAsGuest() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => WelcomePage(backgroundColor: Colors.transparent),
      ),
    );
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: const Size(390, 844), // iPhone 14 Pro as reference
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (_, child) {
        return Builder(
          builder: (context) {
            // Use media query for more reliable scaling
            final mediaQuery = MediaQuery.of(context);
            final textScaleFactor = mediaQuery.textScaleFactor.clamp(0.8, 1.2);

            return MediaQuery(
              data: mediaQuery.copyWith(
                textScaler: TextScaler.linear(textScaleFactor),
              ),
              child: Scaffold(
                backgroundColor: Colors.white,
                body: SafeArea(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return SingleChildScrollView(
                        // Only scroll when keyboard is visible
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.all(32.w),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          child: IntrinsicHeight(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SizedBox(height: 40.h),

                                // Welcome Text
                                Text(
                                  'Welcome',
                                  style: GoogleFonts.poppins(
                                    fontSize: 42.sp,
                                    fontWeight: FontWeight.bold,
                                    color: const Color.fromARGB(
                                      255,
                                      255,
                                      120,
                                      52,
                                    ),
                                  ),
                                ),

                                SizedBox(height: 30.h),

                                // Sign Up Prompt
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Don\'t have an account? ',
                                      style: GoogleFonts.poppins(
                                        fontSize: 11.sp,
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: _navigateToSignup,
                                      child: Text(
                                        '>Sign Up<',
                                        style: GoogleFonts.poppins(
                                          fontSize: 11.sp,
                                          color: const Color.fromARGB(
                                            255,
                                            255,
                                            120,
                                            52,
                                          ),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),

                                SizedBox(height: 24.h),

                                // Email Field
                                TextField(
                                  controller: _emailController,
                                  decoration: InputDecoration(
                                    labelText: 'Email',
                                    labelStyle: GoogleFonts.poppins(
                                      fontSize: 14.sp,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12.r),
                                    ),
                                    prefixIcon: Icon(Icons.email, size: 20.w),
                                    focusedBorder: OutlineInputBorder(
                                      borderSide: BorderSide(
                                        color: const Color.fromARGB(
                                          255,
                                          255,
                                          120,
                                          52,
                                        ),
                                        width: 2.w,
                                      ),
                                      borderRadius: BorderRadius.all(
                                        Radius.circular(12.r),
                                      ),
                                    ),
                                    contentPadding: EdgeInsets.symmetric(
                                      horizontal: 16.w,
                                      vertical: 16.h,
                                    ),
                                  ),
                                  keyboardType: TextInputType.emailAddress,
                                  style: GoogleFonts.poppins(fontSize: 14.sp),
                                ),

                                SizedBox(height: 16.h),

                                // Password Field
                                TextField(
                                  controller: _passwordController,
                                  decoration: InputDecoration(
                                    labelText: 'Password',
                                    labelStyle: GoogleFonts.poppins(
                                      fontSize: 14.sp,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12.r),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderSide: BorderSide(
                                        color: const Color.fromARGB(
                                          255,
                                          255,
                                          120,
                                          52,
                                        ),
                                        width: 2.w,
                                      ),
                                      borderRadius: BorderRadius.all(
                                        Radius.circular(12.r),
                                      ),
                                    ),
                                    prefixIcon: Icon(Icons.lock, size: 20.w),
                                    suffixIcon: IconButton(
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility
                                            : Icons.visibility_off,
                                        size: 20.w,
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          _obscurePassword = !_obscurePassword;
                                        });
                                      },
                                    ),
                                    contentPadding: EdgeInsets.symmetric(
                                      horizontal: 16.w,
                                      vertical: 16.h,
                                    ),
                                  ),
                                  obscureText: _obscurePassword,
                                  style: GoogleFonts.poppins(fontSize: 14.sp),
                                ),

                                SizedBox(height: 16.h),

                                // Stay Signed In and Forgot Password in same row
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    // Stay Signed In Checkbox
                                    Row(
                                      children: [
                                        Checkbox(
                                          value: _staySignedIn,
                                          onChanged: (value) {
                                            setState(() {
                                              _staySignedIn = value ?? true;
                                            });
                                          },
                                          checkColor: const Color.fromARGB(
                                            255,
                                            255,
                                            255,
                                            255,
                                          ),
                                          activeColor: const Color.fromARGB(
                                            255,
                                            255,
                                            120,
                                            52,
                                          ),
                                          materialTapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        Text(
                                          'Stay signed in',
                                          style: GoogleFonts.poppins(
                                            fontSize: 12.sp,
                                          ),
                                        ),
                                      ],
                                    ),

                                    // Forgot Password
                                    TextButton(
                                      onPressed: _navigateToResetPassword,
                                      child: Text(
                                        'Forgot Password?',
                                        style: GoogleFonts.poppins(
                                          fontSize: 10.sp,
                                          color: const Color.fromARGB(
                                            255,
                                            255,
                                            120,
                                            52,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),

                                SizedBox(height: 24.h),

                                // Sign In Button
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color.fromARGB(
                                      255,
                                      255,
                                      120,
                                      52,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12.r),
                                    ),
                                    minimumSize: Size(double.infinity, 50.h),
                                    padding: EdgeInsets.symmetric(
                                      vertical: 14.h,
                                    ),
                                  ),
                                  onPressed: _isLoading ? null : _signIn,
                                  child: _isLoading
                                      ? SizedBox(
                                          height: 20.h,
                                          width: 20.h,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.w,
                                            valueColor: AlwaysStoppedAnimation(
                                              Colors.white,
                                            ),
                                          ),
                                        )
                                      : Text(
                                          'Sign In',
                                          style: GoogleFonts.poppins(
                                            fontSize: 16.sp,
                                            color: Colors.white,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                ),

                                SizedBox(height: 16.h),

                                // Continue as Guest
                                TextButton(
                                  onPressed: _continueAsGuest,
                                  child: Text(
                                    'Continue as Guest',
                                    style: GoogleFonts.poppins(
                                      fontSize: 14.sp,
                                      color: const Color.fromARGB(
                                        255,
                                        255,
                                        120,
                                        52,
                                      ),
                                    ),
                                  ),
                                ),

                                // Spacer to push footer to bottom
                                const Spacer(),

                                // Footer
                                Padding(
                                  padding: EdgeInsets.only(bottom: 20.h),
                                  child: Text(
                                    'Packed 42.',
                                    style: TextStyle(
                                      fontSize: 17.sp,
                                      color: const Color.fromARGB(
                                        255,
                                        255,
                                        120,
                                        52,
                                      ),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
