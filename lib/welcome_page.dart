import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:logger/Logger.dart';
import 'dashboard_page.dart';
import 'login_page.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

final logger = Logger();

class WelcomePage extends StatefulWidget {
  final Color backgroundColor;

  const WelcomePage({super.key, required this.backgroundColor});

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  final TextEditingController _controller = TextEditingController();
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  bool _isLoading = false;

  Future<void> _setupUserDocument(User user, String name) async {
    try {
      final userData = {
        'uid': user.uid,
        'name': name,
        'username': name,
        'realName': name, // ADD THIS: Store realName for guest users
        'isAnonymous': user.isAnonymous,
        'isGuest': true,
        'createdAt': FieldValue.serverTimestamp(),
        'lastLogin': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };
      await _firestore
          .collection('users')
          .doc(user.uid)
          .set(userData); // Use set() not set(..., merge: true) for creation

      logger.i('Guest user document created successfully for UID: ${user.uid}');
    } catch (e) {
      logger.e('Error setting up user document: $e');
      rethrow;
    }
  }

  Future<void> _proceed() async {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Please enter a valid name',
            style: GoogleFonts.poppins(
              color: Colors.white,
              fontSize: 15.sp,
              fontWeight: FontWeight.w500,
            ),
          ),

          behavior: SnackBarBehavior.floating,
          margin: EdgeInsets.symmetric(horizontal: 20.w, vertical: 10.h),
          backgroundColor: Colors.black87,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12.r),
          ),
          duration: const Duration(seconds: 3),
          elevation: 0,
          animation: CurvedAnimation(
            parent: kAlwaysDismissedAnimation,
            curve: Curves.easeOutCubic,
          ),
        ),
      );

      return;
    }
    if (name.length > 50) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Name must be 50 characters or less')),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      User? user = _auth.currentUser;

      // Sign in anonymously if no user is signed in
      if (user == null) {
        final userCredential = await _auth.signInAnonymously();
        user = userCredential.user;
        logger.i('Created anonymous user with UID: ${user?.uid}');
      }

      if (user == null) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Authentication failed - please try again',
              style: GoogleFonts.poppins(
                color: Colors.white,
                fontSize: 15.sp,
                fontWeight: FontWeight.w500,
              ),
            ),

            behavior: SnackBarBehavior.floating,
            margin: EdgeInsets.symmetric(horizontal: 20.w, vertical: 10.h),
            backgroundColor: Colors.black87,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12.r),
            ),
            duration: const Duration(seconds: 3),
            elevation: 0,
          ),
        );
        return;
      }

      // Setup user document
      await _setupUserDocument(user, name);

      logger.i('Guest user setup complete for UID: ${user.uid}, Name: $name');

      // Format bruneiTimeString consistently

      // Navigate to Dashboard
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => DashboardPage(
              realName: name, // ADD THIS: Pass realName (use the name entered)
              username: name,
              backgroundColor: widget.backgroundColor,
              userId: user!.uid,
            ),
          ),
        );
      }
    } on FirebaseAuthException catch (e) {
      logger.e('Firebase Auth Error: ${e.code} - ${e.message}');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Authentication error: ${e.message}')),
        );
      }
    } on FirebaseException catch (e) {
      logger.e('Firestore Error: ${e.code} - ${e.message}');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Database error: ${e.message}')));
      }
    } catch (e) {
      logger.e('Unexpected Error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Error: ${e.toString()}',
              style: GoogleFonts.poppins(
                color: Colors.white,
                fontSize: 15.sp,
                fontWeight: FontWeight.w500,
              ),
            ),

            behavior: SnackBarBehavior.floating,
            margin: EdgeInsets.symmetric(horizontal: 20.w, vertical: 10.h),
            backgroundColor: Colors.black87,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12.r),
            ),
            duration: const Duration(seconds: 3),
            elevation: 0,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _navigateToLogin() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LoginPage(backgroundColor: widget.backgroundColor),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: const Size(390, 844),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (_, child) {
        return Builder(
          builder: (context) {
            final mediaQuery = MediaQuery.of(context);
            final textScaleFactor = mediaQuery.textScaleFactor.clamp(0.8, 1.2);

            return MediaQuery(
              data: mediaQuery.copyWith(
                textScaler: TextScaler.linear(textScaleFactor),
              ),
              child: Scaffold(
                backgroundColor: Colors.white,
                body: Stack(
                  children: [
                    Center(
                      child: Padding(
                        padding: EdgeInsets.all(32.w),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(height: 30.h),
                            Text(
                              'Welcome!',
                              style: GoogleFonts.poppins(
                                fontSize: 32.sp,
                                fontWeight: FontWeight.bold,
                                color: const Color.fromARGB(255, 255, 120, 52),
                              ),
                            ),
                            SizedBox(height: 10.h),
                            Align(
                              alignment: AlignmentGeometry.center,
                              child: Text(
                                'Guests have limited access to app features\n                  signing in is more fun',
                                style: GoogleFonts.poppins(
                                  fontSize: 12.sp,
                                  fontWeight: FontWeight.w400,
                                  color: const Color.fromARGB(
                                    255,
                                    122,
                                    122,
                                    122,
                                  ),
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ),
                            SizedBox(height: 20.h),
                            Container(
                              padding: EdgeInsets.all(1.w),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12.r),
                              ),
                              child: TextField(
                                controller: _controller,
                                decoration: InputDecoration(
                                  labelText: 'Enter your name',
                                  labelStyle: GoogleFonts.poppins(
                                    color: Colors.grey,
                                    fontSize: 14.sp,
                                  ),
                                  filled: true,
                                  fillColor: const Color.fromARGB(
                                    255,
                                    249,
                                    249,
                                    249,
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderSide: BorderSide(
                                      color: const Color.fromARGB(
                                        255,
                                        174,
                                        174,
                                        174,
                                      ),
                                      width: 2.w,
                                    ),
                                    borderRadius: BorderRadius.all(
                                      Radius.circular(12.r),
                                    ),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderSide: BorderSide(
                                      color: const Color.fromARGB(
                                        255,
                                        255,
                                        120,
                                        52,
                                      ),
                                      width: 3.w,
                                    ),
                                    borderRadius: BorderRadius.all(
                                      Radius.circular(12.r),
                                    ),
                                  ),
                                  errorBorder: OutlineInputBorder(
                                    borderSide: BorderSide(
                                      color: Colors.red,
                                      width: 2.w,
                                    ),
                                    borderRadius: BorderRadius.all(
                                      Radius.circular(12.r),
                                    ),
                                  ),
                                  focusedErrorBorder: OutlineInputBorder(
                                    borderSide: BorderSide(
                                      color: Colors.red,
                                      width: 2.w,
                                    ),
                                    borderRadius: BorderRadius.all(
                                      Radius.circular(12.r),
                                    ),
                                  ),
                                ),
                                maxLength: 50,
                                textInputAction: TextInputAction.done,
                                onSubmitted: (_) => _proceed(),
                              ),
                            ),
                            SizedBox(height: 8.h),
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 12.w,
                                vertical: 6.h,
                              ),
                              decoration: BoxDecoration(
                                color: const Color.fromARGB(255, 255, 120, 52),
                                borderRadius: BorderRadius.circular(12.r),
                                border: Border.all(
                                  color: const Color.fromARGB(
                                    255,
                                    251,
                                    217,
                                    187,
                                  ),
                                ),
                              ),

                              child: TextButton(
                                onPressed: _isLoading ? null : _proceed,
                                child: _isLoading
                                    ? SizedBox(
                                        width: 14.w,
                                        height: 14.h,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.w,
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                                Color.fromARGB(
                                                  255,
                                                  255,
                                                  120,
                                                  52,
                                                ),
                                              ),
                                        ),
                                      )
                                    : Text(
                                        'Continue as Guest',
                                        style: GoogleFonts.poppins(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 17.sp,
                                          color: const Color.fromARGB(
                                            255,
                                            255,
                                            255,
                                            255,
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                            SizedBox(height: 5.h),
                            TextButton(
                              onPressed: _navigateToLogin,
                              child: Text(
                                'Sign In',
                                style: GoogleFonts.poppins(
                                  fontSize: 16.sp,
                                  color: const Color.fromARGB(
                                    255,
                                    255,
                                    113,
                                    36,
                                  ),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            SizedBox(height: 16.h),
                          ],
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: EdgeInsets.only(bottom: 17.h),
                        child: Text(
                          'Packed 42.',
                          style: TextStyle(
                            fontSize: 17.sp,
                            color: const Color.fromARGB(255, 255, 120, 52),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
