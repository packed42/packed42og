import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:logger/logger.dart';
import 'package:intl/intl.dart';
import 'package:email_validator/email_validator.dart';
import 'package:provider/provider.dart';
import 'package:packed42/core/date_time_provider.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

final logger = Logger();

class SignupPage extends StatefulWidget {
  final Color backgroundColor;
  final String? friendCode;

  const SignupPage({super.key, required this.backgroundColor, this.friendCode});

  @override
  State<SignupPage> createState() => _SignupPageState();
}

class _SignupPageState extends State<SignupPage> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _realNameController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isCheckingUsername = false;
  bool _usernameTaken = false;
  bool _usernameAvailable = false;
  bool _usernameCheckFailed = false;
  String _usernameError = '';
  ScaffoldMessengerState? _scaffoldMessenger;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scaffoldMessenger = ScaffoldMessenger.of(context);
  }

  void _showError(String message) {
    if (!mounted || _scaffoldMessenger == null) return;
    _scaffoldMessenger!.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _showSuccess(String message) {
    if (!mounted || _scaffoldMessenger == null) return;
    _scaffoldMessenger!.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _checkUsernameAvailability(String username) async {
    if (username.isEmpty) {
      setState(() {
        _usernameTaken = false;
        _usernameAvailable = false;
        _usernameCheckFailed = false;
        _isCheckingUsername = false;
        _usernameError = '';
      });
      return;
    }

    // Basic validation
    if (username.length < 3) {
      setState(() {
        _usernameTaken = false;
        _usernameAvailable = false;
        _usernameCheckFailed = false;
        _isCheckingUsername = false;
        _usernameError = 'Username must be at least 3 characters';
      });
      return;
    }

    if (username.length > 50) {
      setState(() {
        _usernameTaken = false;
        _usernameAvailable = false;
        _usernameCheckFailed = false;
        _isCheckingUsername = false;
        _usernameError = 'Username must be 50 characters or less';
      });
      return;
    }

    // Check for invalid characters
    final validUsernameRegex = RegExp(r'^[a-zA-Z0-9_]+$');
    if (!validUsernameRegex.hasMatch(username)) {
      setState(() {
        _usernameTaken = false;
        _usernameAvailable = false;
        _usernameCheckFailed = false;
        _isCheckingUsername = false;
        _usernameError =
            'Username can only contain letters, numbers, and underscores';
      });
      return;
    }

    setState(() {
      _isCheckingUsername = true;
      _usernameError = '';
      _usernameCheckFailed = false;
    });

    try {
      final lowercaseUsername = username.toLowerCase();
      logger.d('Checking username: $lowercaseUsername');

      final usernameQuery = await _firestore
          .collection('users')
          .where('username', isEqualTo: lowercaseUsername)
          .limit(1)
          .get();

      logger.d('Query results: ${usernameQuery.docs.length} matches');

      setState(() {
        _usernameTaken = usernameQuery.docs.isNotEmpty;
        _usernameAvailable = usernameQuery.docs.isEmpty;
        _isCheckingUsername = false;
        _usernameCheckFailed = false;
      });
    } catch (e) {
      logger.e('Error checking username: $e');
      setState(() {
        _isCheckingUsername = false;
        _usernameTaken = false;
        _usernameAvailable = false;
        _usernameCheckFailed = true;
        _usernameError = 'Unable to check username availability';
      });
    }
  }

  Future<void> _signUp() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();
    final confirmPassword = _confirmPasswordController.text.trim();
    final username = _usernameController.text.trim();
    final realName = _realNameController.text.trim();

    // Basic validation
    if (email.isEmpty ||
        password.isEmpty ||
        username.isEmpty ||
        confirmPassword.isEmpty ||
        realName.isEmpty) {
      _showError('Please fill all fields');
      return;
    }

    if (username.length < 3) {
      _showError('Username must be at least 3 characters long');
      return;
    }

    if (username.length > 50) {
      _showError('Username must be 50 characters or less');
      return;
    }

    // Check for invalid characters
    final validUsernameRegex = RegExp(r'^[a-zA-Z0-9_]+$');
    if (!validUsernameRegex.hasMatch(username)) {
      _showError('Username can only contain letters, numbers, and underscores');
      return;
    }

    if (_usernameTaken) {
      _showError('Username is already taken');
      return;
    }

    if (password != confirmPassword) {
      _showError('Passwords do not match');
      return;
    }

    if (realName.length > 100) {
      _showError('Real name must be 100 characters or less');
      return;
    }

    if (!EmailValidator.validate(email)) {
      _showError('Please enter a valid email address');
      return;
    }

    if (password.length < 6) {
      _showError('Password must be at least 6 characters long');
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      // Step 1: Check if username is available (final check before creating)
      if (!_usernameCheckFailed) {
        final finalUsernameCheck = await _firestore
            .collection('users')
            .where('username', isEqualTo: username.toLowerCase())
            .limit(1)
            .get();

        if (finalUsernameCheck.docs.isNotEmpty) {
          _showError('Username is already taken');
          setState(() {
            _isLoading = false;
            _usernameTaken = true;
          });
          return;
        }
      }

      // Step 2: Check if email is already registered
      final emailQuery = await _firestore
          .collection('users')
          .where('email', isEqualTo: email)
          .limit(1)
          .get();

      if (emailQuery.docs.isNotEmpty) {
        _showError('Email is already registered');
        setState(() {
          _isLoading = false;
        });
        return;
      }

      // Step 3: Create user in Firebase Auth
      logger.i('Creating user in Firebase Auth...');
      final userCredential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      final user = userCredential.user;
      if (user != null) {
        logger.i('Firebase Auth user created: ${user.uid}');

        // Step 4: Create user document in Firestore
        final userData = {
          'uid': user.uid,
          'username': username.toLowerCase(),
          'realName': realName,
          'email': email,
          'isAnonymous': false,
          'isGuest': false,
          'createdAt': FieldValue.serverTimestamp(),
          'lastLogin': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
          'healthGoals': {
            'calorieGoal': 0,
            'proteinGoal': 0,
            'carbGoal': 0,
            'fatGoal': 0,
          },
          'height': 0.0,
          'weight': 0.0,
          'bmi': 0.0,
          'goalsSet': false,
        };

        logger.i('Creating user document in Firestore...');
        await _firestore.collection('users').doc(user.uid).set(userData);
        logger.i('User document created successfully');

        // Step 5: Navigate to dashboard
        final localTime = Provider.of<DateTimeProvider>(
          context,
          listen: false,
        ).localNow;
        final formattedTime = DateFormat(
          'yyyy-MM-dd HH:mm:ss',
        ).format(localTime);

        if (mounted) {
          _showSuccess('Account created successfully!');
          Navigator.pushReplacementNamed(
            context,
            '/dashboard',
            arguments: {
              'realName': realName,
              'username': username.toLowerCase(),
              'localTimeString': formattedTime,
              'userId': user.uid,
            },
          );
        }
      }
    } on FirebaseAuthException catch (e) {
      logger.e('Firebase Auth Error: ${e.code} - ${e.message}');

      String errorMessage;
      switch (e.code) {
        case 'email-already-in-use':
          errorMessage =
              'This email is already registered. Please sign in instead.';
          break;
        case 'weak-password':
          errorMessage =
              'Password is too weak. Please use a stronger password.';
          break;
        case 'invalid-email':
          errorMessage = 'Invalid email address format.';
          break;
        case 'operation-not-allowed':
          errorMessage = 'Email/password accounts are not enabled.';
          break;
        case 'network-request-failed':
          errorMessage =
              'Network error. Please check your internet connection.';
          break;
        default:
          errorMessage = 'Sign up failed: ${e.message}';
      }
      _showError(errorMessage);
    } catch (e) {
      logger.e('Unexpected error during signup: $e');
      _showError('An unexpected error occurred. Please try again.');
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  String? _validateEmail(String value) {
    if (value.isEmpty) return null;
    if (!EmailValidator.validate(value)) {
      return 'Please enter a valid email';
    }
    return null;
  }

  void _navigateToLogin() {
    if (mounted) {
      final localTime = Provider.of<DateTimeProvider>(
        context,
        listen: false,
      ).localNow;
      final formattedTime = DateFormat('yyyy-MM-dd HH:mm:ss').format(localTime);
      Navigator.pushNamed(
        context,
        '/login',
        arguments: {'localTimeString': formattedTime},
      );
    }
  }

  Widget _buildUsernameIcon() {
    if (_isCheckingUsername) {
      return SizedBox(
        width: 20.w,
        height: 20.h,
        child: CircularProgressIndicator(strokeWidth: 2.w),
      );
    } else if (_usernameController.text.isEmpty) {
      return const SizedBox.shrink();
    } else if (_usernameTaken) {
      return Icon(Icons.cancel, color: Colors.red, size: 20.w);
    } else if (_usernameAvailable) {
      return Icon(Icons.check_circle, color: Colors.green, size: 20.w);
    } else if (_usernameCheckFailed) {
      return Icon(Icons.warning, color: Colors.orange, size: 20.w);
    } else if (_usernameError.isNotEmpty) {
      return Icon(Icons.error, color: Colors.orange, size: 20.w);
    } else {
      return const SizedBox.shrink();
    }
  }

  String? _getUsernameErrorText() {
    if (_usernameError.isNotEmpty) {
      return _usernameError;
    } else if (_usernameTaken) {
      return 'Username is already taken';
    } else if (_usernameAvailable) {
      return null;
    } else if (_usernameCheckFailed) {
      return 'Cannot check username availability';
    } else if (_usernameController.text.isNotEmpty &&
        _usernameController.text.length < 3) {
      return 'Username must be at least 3 characters';
    }
    return null;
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
                body: SingleChildScrollView(
                  padding: EdgeInsets.all(32.w),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(height: 24.h),
                      Text(
                        'Create Account',
                        style: GoogleFonts.poppins(
                          fontSize: 32.sp,
                          fontWeight: FontWeight.bold,
                          color: const Color.fromARGB(255, 255, 120, 52),
                        ),
                      ),
                      SizedBox(height: 8.h),
                      Text(
                        'Join us and start your nutrition journey',
                        style: GoogleFonts.poppins(
                          fontSize: 16.sp,
                          color: Colors.grey[700],
                        ),
                      ),
                      SizedBox(height: 32.h),

                      // Real Name Field
                      TextField(
                        controller: _realNameController,
                        decoration: InputDecoration(
                          labelText: 'Your Name',
                          labelStyle: GoogleFonts.poppins(
                            textStyle: TextStyle(
                              color: const Color.fromARGB(255, 140, 140, 140),
                              fontSize: 14.sp,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12.r),
                          ),
                          prefixIcon: Icon(Icons.person_outline, size: 20.w),
                          hintText: 'Enter your name',
                          hintStyle: GoogleFonts.poppins(
                            textStyle: TextStyle(
                              color: const Color.fromARGB(255, 140, 140, 140),
                              fontSize: 14.sp,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        maxLength: 100,
                        textCapitalization: TextCapitalization.words,
                      ),

                      SizedBox(height: 16.h),

                      // Username Field
                      TextField(
                        controller: _usernameController,
                        decoration: InputDecoration(
                          labelText: 'Username',
                          labelStyle: GoogleFonts.poppins(
                            textStyle: TextStyle(
                              color: const Color.fromARGB(255, 140, 140, 140),
                              fontSize: 14.sp,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12.r),
                          ),
                          prefixIcon: Icon(Icons.person, size: 20.w),
                          hintText:
                              'Choose a unique username (3-50 characters)',
                          hintStyle: GoogleFonts.poppins(
                            textStyle: TextStyle(
                              color: const Color.fromARGB(255, 140, 140, 140),
                              fontSize: 14.sp,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          suffixIcon: _buildUsernameIcon(),
                          errorText: _getUsernameErrorText(),
                        ),
                        maxLength: 50,
                        onChanged: (value) {
                          // Clear previous status
                          setState(() {
                            _usernameTaken = false;
                            _usernameAvailable = false;
                            _usernameCheckFailed = false;
                            _usernameError = '';
                          });

                          // Debounced username check
                          Future.delayed(const Duration(milliseconds: 800), () {
                            if (mounted &&
                                value == _usernameController.text.trim()) {
                              _checkUsernameAvailability(value);
                            }
                          });
                        },
                      ),

                      SizedBox(height: 16.h),

                      // Email Field
                      TextField(
                        controller: _emailController,
                        decoration: InputDecoration(
                          labelText: 'Email',
                          labelStyle: GoogleFonts.poppins(
                            textStyle: TextStyle(
                              color: const Color.fromARGB(255, 140, 140, 140),
                              fontSize: 14.sp,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12.r),
                          ),
                          prefixIcon: Icon(Icons.email, size: 20.w),
                          errorText: _validateEmail(_emailController.text),
                        ),
                        keyboardType: TextInputType.emailAddress,
                        onChanged: (value) {
                          setState(() {});
                        },
                      ),

                      SizedBox(height: 16.h),

                      // Password Field
                      TextField(
                        controller: _passwordController,
                        decoration: InputDecoration(
                          labelText: 'Password',
                          labelStyle: GoogleFonts.poppins(
                            textStyle: TextStyle(
                              color: const Color.fromARGB(255, 140, 140, 140),
                              fontSize: 14.sp,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12.r),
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
                          hintText: 'At least 6 characters',
                        ),
                        obscureText: _obscurePassword,
                      ),

                      SizedBox(height: 16.h),

                      // Confirm Password Field
                      TextField(
                        controller: _confirmPasswordController,
                        decoration: InputDecoration(
                          labelText: 'Confirm Password',
                          labelStyle: GoogleFonts.poppins(
                            textStyle: TextStyle(
                              color: const Color.fromARGB(255, 140, 140, 140),
                              fontSize: 14.sp,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12.r),
                          ),
                          prefixIcon: Icon(Icons.lock_outline, size: 20.w),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscureConfirmPassword
                                  ? Icons.visibility
                                  : Icons.visibility_off,
                              size: 20.w,
                            ),
                            onPressed: () {
                              setState(() {
                                _obscureConfirmPassword =
                                    !_obscureConfirmPassword;
                              });
                            },
                          ),
                          errorText:
                              _passwordController.text.isNotEmpty &&
                                  _confirmPasswordController.text.isNotEmpty &&
                                  _passwordController.text !=
                                      _confirmPasswordController.text
                              ? 'Passwords do not match'
                              : null,
                        ),
                        obscureText: _obscureConfirmPassword,
                        onChanged: (value) {
                          setState(() {});
                        },
                      ),

                      SizedBox(height: 32.h),

                      // Sign Up Button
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
                        ),
                        onPressed: _isLoading ? null : _signUp,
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
                                'Create Account',
                                style: GoogleFonts.poppins(
                                  fontSize: 16.sp,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),

                      SizedBox(height: 16.h),

                      // Login Link
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Already have an account? ',
                            style: GoogleFonts.poppins(fontSize: 14.sp),
                          ),
                          TextButton(
                            onPressed: _isLoading ? null : _navigateToLogin,
                            child: Text(
                              'Sign In',
                              style: GoogleFonts.poppins(
                                fontSize: 14.sp,
                                color: const Color.fromARGB(255, 255, 120, 52),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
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
    _emailController.dispose();
    _passwordController.dispose();
    _usernameController.dispose();
    _realNameController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }
}
