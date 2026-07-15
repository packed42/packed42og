import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../scaling_utils.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import 'dart:async';
import '/services/user_service.dart';
import '/services/community_service.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'smartsuggestionswidget.dart';

class Nutrition extends StatefulWidget {
  const Nutrition({super.key});

  @override
  State<Nutrition> createState() => _NutritionState();
}

class LoggedMeal {
  final String id;
  final String mealType;
  final String? imagePath;
  final String description;
  final DateTime timestamp;
  final double protein;
  final double carbs;
  final double fats;

  LoggedMeal({
    required this.id,
    required this.mealType,
    this.imagePath,
    required this.description,
    required this.timestamp,
    required this.protein,
    required this.carbs,
    required this.fats,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'mealType': mealType,
      'imagePath': imagePath,
      'description': description,
      'timestamp': timestamp,
      'protein': protein,
      'carbs': carbs,
      'fats': fats,
    };
  }

  static LoggedMeal fromMap(Map<String, dynamic> map) {
    return LoggedMeal(
      id: map['id'] ?? '',
      mealType: map['mealType'] ?? 'Unknown',
      imagePath: map['imagePath'],
      description: map['description'] ?? 'No description',
      timestamp: (map['timestamp'] is Timestamp)
          ? (map['timestamp'] as Timestamp).toDate()
          : DateTime.now(),
      protein: (map['protein'] ?? 0.0).toDouble(),
      carbs: (map['carbs'] ?? 0.0).toDouble(),
      fats: (map['fats'] ?? 0.0).toDouble(),
    );
  }
}

class _NutritionState extends State<Nutrition> {
  StreamSubscription<DocumentSnapshot>? _nutritionSubscription;
  bool _isListening = false;
  final ImagePicker _imagePicker = ImagePicker();

  Map<String, String> mealStatus = {
    'Breakfast': 'not_set',
    'Lunch': 'not_set',
    'Dinner': 'not_set',
  };

  Map<String, String> mealNotes = {'Breakfast': '', 'Lunch': '', 'Dinner': ''};

  Map<String, List<LoggedMeal>> _loggedMeals = {
    'Breakfast': [],
    'Lunch': [],
    'Dinner': [],
  };

  final Map<String, bool> _expandedMeals = {
    'Breakfast': false,
    'Lunch': false,
    'Dinner': false,
  };

  final List<String> _defaultMealImages = [
    'assets/img/box1.png',
    'assets/img/box2.png',
  ];

  Map<String, String> _todayMoodData = {};
  Timer? _mealCheckTimer;
  final user = FirebaseAuth.instance.currentUser;
  int _refreshCounter = 0;
  late GlobalKey _suggestionsKey;

  @override
  void initState() {
    super.initState();
    _suggestionsKey = GlobalKey();
    _loadFirestoreData();
    _loadTodayMood();
    _setupLoggedMealsStream();
    _mealCheckTimer = Timer.periodic(const Duration(hours: 1), (timer) {
      _checkAndRecordNotSetMeals();
    });
  }

  @override
  void dispose() {
    _mealCheckTimer?.cancel();
    super.dispose();
  }

  bool _isMealLocked(String meal) {
    final now = DateTime.now();
    final currentHour = now.hour;
    final currentMinute = now.minute;

    if (meal == 'Breakfast') {
      return currentHour < 6 ||
          currentHour > 10 ||
          (currentHour == 10 && currentMinute > 59);
    } else if (meal == 'Lunch') {
      return currentHour < 11 ||
          currentHour > 16 ||
          (currentHour == 16 && currentMinute > 59);
    } else if (meal == 'Dinner') {
      return currentHour < 17 ||
          currentHour > 22 ||
          (currentHour == 22 && currentMinute > 59);
    }
    return true;
  }

  Future<void> recordMealBehavior({
    required String meal,
    required String behavior,
    String? mealId,
    DateTime? timestamp,
  }) async {
    if (user == null) return;

    final now = timestamp ?? DateTime.now();
    final todayDoc = DateFormat('yyyy-MM-dd').format(now);

    await FirebaseFirestore.instance
        .collection('users')
        .doc(user!.uid)
        .collection('mealBehaviors')
        .add({
          'meal': meal,
          'behavior': behavior,
          'mealId': mealId,
          'timestamp': FieldValue.serverTimestamp(),
          'date': todayDoc,
          'hour': now.hour,
          'mealTimeRange': _getMealTimeRange(meal),
        });
  }

  Future<void> _loadFirestoreData() async {
    if (user == null) return;

    try {
      final todayDoc = DateFormat('yyyy-MM-dd').format(DateTime.now());
      final mealDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user!.uid)
          .collection('mealTracking')
          .doc(todayDoc)
          .get();

      if (mealDoc.exists) {
        _updateMealData(mealDoc.data()!);
      }

      if (!_isListening) {
        _setupNutritionStream();
      }
    } catch (e) {
      debugPrint("Error loading Firestore data: $e");
    }
  }

  void _updateMealData(Map<String, dynamic> data) {
    if (mounted) {
      setState(() {
        mealStatus = Map<String, String>.from(
          data['mealStatus'] ??
              {'Breakfast': 'not_set', 'Lunch': 'not_set', 'Dinner': 'not_set'},
        );
        mealNotes = Map<String, String>.from(
          data['mealNotes'] ?? {'Breakfast': '', 'Lunch': '', 'Dinner': ''},
        );
      });
    }
  }

  void _setupNutritionStream() {
    if (user == null) return;

    final todayDoc = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final nutritionRef = FirebaseFirestore.instance
        .collection('users')
        .doc(user!.uid)
        .collection('mealTracking')
        .doc(todayDoc);

    _nutritionSubscription?.cancel();

    _nutritionSubscription = nutritionRef.snapshots().listen(
      (snapshot) {
        if (snapshot.exists && mounted) {
          _updateMealData(snapshot.data()!);
        }
      },
      onError: (error) {
        debugPrint('Meal tracking stream error: $error');
      },
    );
    _isListening = true;
  }

  void _checkAndRecordNotSetMeals() {
    final now = DateTime.now();
    final currentHour = now.hour;

    mealStatus.forEach((meal, status) {
      if (status == 'not_set' && _isMealTimePassed(meal, currentHour)) {
        recordMealBehavior(meal: meal, behavior: 'not_set', timestamp: now);
      }
    });
  }

  bool _isMealTimePassed(String meal, int currentHour) {
    if (meal == 'Breakfast') return currentHour > 10;
    if (meal == 'Lunch') return currentHour > 16;
    if (meal == 'Dinner') return currentHour > 22;
    return false;
  }

  Future<void> _loadTodayMood() async {
    if (user == null) return;

    try {
      final todayDoc = DateFormat('yyyy-MM-dd').format(DateTime.now());
      final moodDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user!.uid)
          .collection('moodChecks')
          .doc(todayDoc)
          .get();

      if (moodDoc.exists && mounted) {
        final data = moodDoc.data()!;
        final timestamp = data['timestamp']?.toDate();

        setState(() {
          _todayMoodData = {
            'mood': data['mood'] ?? '',
            'timestamp': timestamp?.toIso8601String() ?? '',
          };
        });
      }
    } catch (e) {
      debugPrint('Error loading today\'s mood: $e');
    }
  }

  void _setupLoggedMealsStream() {
    if (user == null) return;

    final today = DateTime.now();
    final startOfDay = DateTime(today.year, today.month, today.day);
    final endOfDay = DateTime(today.year, today.month, today.day, 23, 59, 59);

    FirebaseFirestore.instance
        .collection('users')
        .doc(user!.uid)
        .collection('loggedMeals')
        .where('timestamp', isGreaterThan: startOfDay)
        .where('timestamp', isLessThan: endOfDay)
        .orderBy('timestamp', descending: true)
        .snapshots()
        .listen(
          (snapshot) {
            if (mounted) {
              setState(() {
                _loggedMeals = {'Breakfast': [], 'Lunch': [], 'Dinner': []};

                for (var doc in snapshot.docs) {
                  final data = doc.data();
                  final loggedMeal = LoggedMeal.fromMap(data);

                  if (_loggedMeals.containsKey(loggedMeal.mealType)) {
                    _loggedMeals[loggedMeal.mealType]!.add(loggedMeal);
                  }
                }
                _refreshCounter++;
              });
            }
          },
          onError: (error) {
            debugPrint('Logged meals stream error: $error');
          },
        );
  }

  String _getMealTimeRange(String meal) {
    if (meal == 'Breakfast') return '6:00 AM–11:00 AM';
    if (meal == 'Lunch') return '11:00 AM–5:00 PM';
    if (meal == 'Dinner') return '5:00 PM–10:00 PM';
    return '';
  }

  Future<void> _updateMealStatus(
    String meal,
    String status, {
    String note = '',
  }) async {
    if (user == null) return;

    final todayDoc = DateFormat('yyyy-MM-dd').format(DateTime.now());

    await recordMealBehavior(
      meal: meal,
      behavior: status == 'skipped' ? 'skipped' : 'not_set',
      timestamp: DateTime.now(),
    );

    await FirebaseFirestore.instance
        .collection('users')
        .doc(user!.uid)
        .collection('mealTracking')
        .doc(todayDoc)
        .set({
          'mealStatus': {...mealStatus, meal: status},
          'mealNotes': {...mealNotes, meal: note},
          'lastUpdated': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

    if (mounted) {
      setState(() {
        mealStatus[meal] = status;
        _refreshCounter++;
      });
    }
  }

  Future<String?> _uploadMealImage(String imagePath) async {
    if (user == null) return null;

    try {
      final File imageFile = File(imagePath);
      if (!imageFile.existsSync()) return null;

      final String fileName =
          'meal_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final Reference storageRef = FirebaseStorage.instance
          .ref()
          .child('meal_images')
          .child(user!.uid)
          .child(fileName);

      final UploadTask uploadTask = storageRef.putFile(imageFile);
      final TaskSnapshot snapshot = await uploadTask;
      return await snapshot.ref.getDownloadURL();
    } catch (e) {
      debugPrint('Error uploading image: $e');
      return null;
    }
  }

  void _promptMealLogging(String mealType) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text(
          'Log $mealType',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(34),
            fontWeight: FontWeight.w600,
          ),
        ),
        content: Text(
          'Would you like to take a picture of your meal?',
          maxLines: 2,
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(15),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _startMealLogging(mealType, null);
            },
            child: Text(
              'No thanks, just log.',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(15),
                color: Colors.black,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _chooseFromGallery(mealType);
            },
            child: Text(
              'Choose from Gallery',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(15),
                color: Colors.blue,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _takeMealPicture(mealType);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF7B39),
              padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(15)),
            ),
            child: Text(
              'Take Picture',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(15),
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _chooseFromGallery(String mealType) async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );

      if (image != null && mounted) {
        _startMealLogging(mealType, image.path);
      }
    } catch (e) {
      _showSnackBar('Failed to choose image from gallery: $e');
    }
  }

  Future<void> _takeMealPicture(String mealType) async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.camera,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );

      if (image != null && mounted) {
        _startMealLogging(mealType, image.path);
      }
    } catch (e) {
      _showSnackBar('Failed to take picture: $e');
    }
  }

  void _startMealLogging(String mealType, String? imagePath) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _MealLoggingWizardContent(
        mealType: mealType,
        imagePath: imagePath,
        recordMealBehavior: recordMealBehavior,
        onMealLogged: () {
          if (mounted) {
            setState(() {
              _refreshCounter++;
            });
          }
        },
      ),
    );
  }

  void _toggleMealExpansion(String meal) {
    setState(() {
      _expandedMeals[meal] = !_expandedMeals[meal]!;
    });
  }

  int _getStableRandomIndex(String mealId, int maxLength) {
    return mealId.hashCode.abs() % maxLength;
  }

  Map<String, String> _parseMealDescription(String description) {
    String title = '';
    String desc = '';
    String drink = '';

    if (description.contains('[') && description.contains(']')) {
      final startIndex = description.indexOf('[');
      final endIndex = description.indexOf(']');

      if (startIndex < endIndex) {
        drink = description.substring(startIndex + 1, endIndex).trim();
        final mainPart = description.substring(0, startIndex).trim();

        if (mainPart.contains(':')) {
          final colonIndex = mainPart.indexOf(':');
          title = mainPart.substring(0, colonIndex).trim();
          desc = mainPart.substring(colonIndex + 1).trim();
        } else {
          title = mainPart;
        }
      } else {
        title = description;
      }
    } else if (description.contains(':')) {
      final colonIndex = description.indexOf(':');
      title = description.substring(0, colonIndex).trim();
      desc = description.substring(colonIndex + 1).trim();
    } else {
      title = description;
    }

    return {'title': title, 'description': desc, 'drink': drink};
  }

  String _getEmojiForMood(String mood) {
    switch (mood.toLowerCase()) {
      case 'good':
        return '😊';
      case 'okay':
        return '😐';
      case 'down':
        return '😔';
      case 'tired':
        return '😴';
      case 'anxious':
        return '😰';
      case 'frustrated':
        return '😡';
      default:
        return '😊';
    }
  }

  void _shareMealToCommunity(LoggedMeal meal) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Share to Community',
          style: TextStyle(fontSize: ScalingUtils.getResponsiveFontSize(16.0)),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Share this ${meal.mealType} meal with your friends?'),
            SizedBox(height: ScalingUtils.getResponsiveDimension(8.0)),
            if (meal.imagePath != null)
              Container(
                height: ScalingUtils.getResponsiveDimension(100.0),
                width: double.infinity,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(
                    ScalingUtils.getResponsiveDimension(8.0),
                  ),
                  image: DecorationImage(
                    image: FileImage(File(meal.imagePath!)),
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            SizedBox(height: ScalingUtils.getResponsiveDimension(8.0)),
            Text(
              meal.description,
              style: TextStyle(
                fontSize: ScalingUtils.getResponsiveFontSize(14.0),
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Cancel',
              style: TextStyle(
                fontSize: ScalingUtils.getResponsiveFontSize(14.0),
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              await _performMealSharing(meal);
            },
            child: Text(
              'Share',
              style: TextStyle(
                fontSize: ScalingUtils.getResponsiveFontSize(14.0),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _performMealSharing(LoggedMeal meal) async {
    if (user == null) return;

    try {
      final communityService = CommunityService();
      final userName = await UserService.getDisplayName(user!.uid);

      String? imageUrl;
      if (meal.imagePath != null) {
        imageUrl = await _uploadMealImage(meal.imagePath!);
      }

      String shareMessage =
          "I just had ${meal.mealType.toLowerCase()}: ${meal.description}";

      await communityService.createPost(
        user!.uid,
        shareMessage,
        userName ?? 'User',
        mealType: meal.mealType,
        mealImagePath: meal.imagePath,
        mealImageUrl: imageUrl,
      );

      _showSnackBar(
        'Meal shared to community and friend feeds!',
        isError: false,
      );
    } catch (e) {
      debugPrint('Error sharing meal: $e');
      _showSnackBar('Error sharing meal: $e');
    }
  }

  Future<void> _logMoodCheck(String mood) async {
    if (user == null) return;

    if (_todayMoodData.isNotEmpty) {
      _showSnackBar(
        'You already logged your mood today!',
        isError: false,
        isWarning: true,
      );
      return;
    }

    try {
      final todayDoc = DateFormat('yyyy-MM-dd').format(DateTime.now());

      await FirebaseFirestore.instance
          .collection('users')
          .doc(user!.uid)
          .collection('moodChecks')
          .doc(todayDoc)
          .set({
            'mood': mood,
            'timestamp': FieldValue.serverTimestamp(),
            'date': todayDoc,
          }, SetOptions(merge: true));

      if (mounted) {
        setState(() {
          _todayMoodData = {
            'mood': mood,
            'timestamp': DateTime.now().toIso8601String(),
          };
        });
      }

      _showSnackBar('Thanks for checking in today! 💙', isError: false);
    } catch (e) {
      debugPrint('Error logging mood: $e');
      _showSnackBar('Failed to save mood: $e');
    }
  }

  void _showSnackBar(
    String message, {
    bool isError = true,
    bool isWarning = false,
  }) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isWarning
              ? Colors.orange
              : (isError ? Colors.red : Colors.green),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ScalingUtils.initializeWithContext(context);

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.only(
            top:
                ScalingUtils.screenHeight * ScalingUtils.scaledTopPaddingFactor,
            left:
                ScalingUtils.screenWidth * ScalingUtils.scaledSidePaddingFactor,
            right:
                ScalingUtils.screenWidth * ScalingUtils.scaledSidePaddingFactor,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Nutrition",
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(40),
                  fontWeight: FontWeight.w500,
                ),
              ),
              SizedBox(
                height:
                    ScalingUtils.screenHeight *
                    ScalingUtils.scaledSmallSpacingFactor,
              ),
              Text(
                "Track your meals for a healthier routine",
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(18),
                  color: const Color.fromARGB(255, 64, 63, 63),
                  fontWeight: FontWeight.w400,
                ),
              ),
              SizedBox(
                height:
                    ScalingUtils.screenHeight *
                    ScalingUtils.scaledSmallSpacingFactor,
              ),
              Text(
                "Focus on building consistent eating habits",
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(16),
                  color: const Color.fromARGB(255, 64, 63, 63),
                  fontWeight: FontWeight.w400,
                  fontStyle: FontStyle.italic,
                ),
              ),
              SizedBox(
                height:
                    ScalingUtils.screenHeight *
                    ScalingUtils.scaledLargeSpacingFactor,
              ),
              _buildMealTrackingCard(context),
              SizedBox(
                height:
                    ScalingUtils.screenHeight *
                    ScalingUtils.scaledMediumSpacingFactor,
              ),
              _buildMealSectionsColumn(context),
              SizedBox(
                height:
                    ScalingUtils.screenHeight *
                    ScalingUtils.scaledLargeSpacingFactor,
              ),
              _buildSmartSuggestions(context),
              SizedBox(
                height:
                    ScalingUtils.screenHeight *
                    ScalingUtils.scaledMediumSpacingFactor,
              ),
              _buildMentalHealth(context),
              SizedBox(
                height:
                    ScalingUtils.screenHeight *
                    ScalingUtils.scaledLargeSpacingFactor,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMealTrackingCard(BuildContext context) {
    final breakfastStatus = mealStatus['Breakfast'] ?? 'not_set';
    final lunchStatus = mealStatus['Lunch'] ?? 'not_set';
    final dinnerStatus = mealStatus['Dinner'] ?? 'not_set';

    final mealsSkipped = [
      breakfastStatus,
      lunchStatus,
      dinnerStatus,
    ].where((status) => status == 'skipped').length;
    final totalLoggedMeals = _loggedMeals.values
        .expand((meals) => meals)
        .length;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(
        ScalingUtils.screenWidth * ScalingUtils.scaledCardPaddingFactor,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(ScalingUtils.screenWidth * 0.05),
        gradient: const RadialGradient(
          colors: [
            Color.fromARGB(255, 245, 239, 239),
            Color.fromARGB(255, 255, 255, 255),
            Color.fromARGB(255, 221, 221, 222),
          ],
          radius: 1.1,
          center: Alignment.center,
        ),
        border: Border.all(
          color: const Color.fromARGB(255, 0, 24, 62).withOpacity(0.8),
          width: ScalingUtils.screenWidth * 0.015,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color.fromARGB(255, 207, 207, 207).withOpacity(0.8),
            spreadRadius: 3,
            blurRadius: 4,
            offset: const Offset(2, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Today\'s Meals',
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(25),
                  fontWeight: FontWeight.w600,
                  color: const Color.fromARGB(255, 51, 51, 51),
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal:
                      ScalingUtils.screenWidth *
                      ScalingUtils.scaledSidePaddingFactor *
                      0.5,
                  vertical:
                      ScalingUtils.screenHeight *
                      ScalingUtils.scaledButtonHeightFactor *
                      0.3,
                ),
                decoration: BoxDecoration(
                  color: const Color.fromARGB(255, 0, 24, 71),
                  borderRadius: BorderRadius.circular(
                    ScalingUtils.screenWidth * 0.03,
                  ),
                ),
                child: Text(
                  '$totalLoggedMeals logged',
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(15),
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(
            height:
                ScalingUtils.screenHeight *
                ScalingUtils.scaledMediumSpacingFactor,
          ),
          Container(
            padding: EdgeInsets.all(
              ScalingUtils.screenWidth *
                  ScalingUtils.scaledCardPaddingFactor *
                  0.6,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildMealSummaryItem(
                  'Breakfast',
                  breakfastStatus,
                  _loggedMeals['Breakfast']?.length ?? 0,
                  context,
                ),
                _buildMealSummaryItem(
                  'Lunch',
                  lunchStatus,
                  _loggedMeals['Lunch']?.length ?? 0,
                  context,
                ),
                _buildMealSummaryItem(
                  'Dinner',
                  dinnerStatus,
                  _loggedMeals['Dinner']?.length ?? 0,
                  context,
                ),
              ],
            ),
          ),
          SizedBox(
            height:
                ScalingUtils.screenHeight *
                ScalingUtils.scaledSmallSpacingFactor,
          ),
          Container(
            height: 1,
            width: double.infinity,
            color: const Color.fromARGB(255, 212, 212, 212),
          ),
          SizedBox(
            height:
                ScalingUtils.screenHeight *
                ScalingUtils.scaledMediumSpacingFactor,
          ),
          if (totalLoggedMeals == 0)
            _buildSummaryRow(
              'No meals logged yet - start tracking your meals!',
              Colors.grey[700]!,
            )
          else if (totalLoggedMeals == 1)
            _buildSummaryRow(
              'Great start! You\'ve logged $totalLoggedMeals meal today',
              Colors.blue[600]!,
            )
          else if (totalLoggedMeals == 2)
            _buildSummaryRow(
              'Good progress! $totalLoggedMeals meals logged today',
              Colors.orange[600]!,
            )
          else
            _buildSummaryRow(
              'Excellent! $totalLoggedMeals meals logged today',
              const Color.fromARGB(255, 52, 52, 52),
            ),
          if (mealsSkipped > 0) ...[
            SizedBox(
              height:
                  ScalingUtils.screenHeight *
                  ScalingUtils.scaledSmallSpacingFactor,
            ),
            _buildSummaryRow(
              '$mealsSkipped meal${mealsSkipped > 1 ? 's' : ''} skipped today',
              const Color.fromARGB(255, 48, 48, 48),
              isBold: false,
            ),
          ],
          SizedBox(
            height:
                ScalingUtils.screenHeight *
                ScalingUtils.scaledSmallSpacingFactor,
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryRow(String text, Color color, {bool isBold = true}) {
    return Row(
      children: [
        Text(
          '• ',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(17),
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(14),
              color: color,
              fontWeight: isBold ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMealSummaryItem(
    String meal,
    String status,
    int loggedCount,
    BuildContext context,
  ) {
    Color mealColor;
    IconData mealIcon;

    switch (meal) {
      case 'Breakfast':
        mealColor = const Color.fromARGB(255, 249, 179, 0);
        mealIcon = Icons.wb_sunny_outlined;
        break;
      case 'Lunch':
        mealColor = const Color.fromARGB(255, 140, 112, 85);
        mealIcon = Icons.cloud_circle;
        break;
      case 'Dinner':
        mealColor = const Color.fromARGB(255, 0, 62, 96);
        mealIcon = Icons.nights_stay_outlined;
        break;
      default:
        mealColor = Colors.grey;
        mealIcon = Icons.restaurant;
    }

    Color statusColor = mealColor;
    String statusText = 'Not set';
    IconData statusIcon = Icons.crop_square;

    switch (status) {
      case 'eaten':
        statusColor = Colors.green;
        statusText = 'Eaten';
        statusIcon = Icons.check_circle;
        break;
      case 'skipped':
        statusColor = Colors.red;
        statusText = 'Skipped';
        statusIcon = Icons.cancel;
        break;
      case 'another':
        statusColor = Colors.orange;
        statusText = 'Another';
        statusIcon = Icons.change_circle;
        break;
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width:
                  ScalingUtils.screenWidth *
                  ScalingUtils.scaledMealSummarySizeFactor,
              height:
                  ScalingUtils.screenWidth *
                  ScalingUtils.scaledMealSummarySizeFactor,
              decoration: BoxDecoration(
                color: _isMealLocked(meal)
                    ? mealColor.withOpacity(0.13)
                    : mealColor.withOpacity(0.3),
                borderRadius: BorderRadius.circular(
                  ScalingUtils.screenWidth * 0.03,
                ),
              ),
              child: Icon(
                mealIcon,
                size:
                    ScalingUtils.screenWidth *
                    ScalingUtils.scaledMealIconSizeFactor,
                color: _isMealLocked(meal) ? Colors.white : mealColor,
              ),
            ),
            if (loggedCount > 0)
              Positioned(
                top: -ScalingUtils.screenWidth * 0.01,
                right: -ScalingUtils.screenWidth * 0.01,
                child: Container(
                  padding: EdgeInsets.all(
                    ScalingUtils.screenWidth *
                        ScalingUtils.scaledDotSizeFactor *
                        0.4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: mealColor,
                      width: ScalingUtils.screenWidth * 0.004,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.1),
                        blurRadius: 2,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Text(
                    '$loggedCount',
                    style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(11),
                      fontWeight: FontWeight.bold,
                      color: mealColor,
                    ),
                  ),
                ),
              ),
          ],
        ),
        SizedBox(
          height:
              ScalingUtils.screenHeight * ScalingUtils.scaledSmallSpacingFactor,
        ),
        SizedBox(
          width:
              ScalingUtils.screenWidth *
              ScalingUtils.scaledMealSummarySizeFactor,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      meal,
                      style: GoogleFonts.poppins(
                        fontSize: ScalingUtils.getResponsiveFontSize(13),
                        fontWeight: FontWeight.w700,
                        color: _isMealLocked(meal)
                            ? mealColor.withOpacity(0.13)
                            : mealColor.withOpacity(0.76),
                      ),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  SizedBox(
                    width:
                        ScalingUtils.screenWidth *
                        ScalingUtils.scaledDotSpacingFactor *
                        0.5,
                  ),
                  Icon(
                    statusIcon,
                    size: ScalingUtils.getResponsiveFontSize(12),
                    color: _isMealLocked(meal)
                        ? mealColor.withOpacity(0.3)
                        : statusColor,
                  ),
                ],
              ),
              Text(
                statusText,
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(12),
                  color: statusColor,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
              if (loggedCount > 0)
                Text(
                  '$loggedCount logged',
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(10),
                    color: mealColor,
                    fontWeight: FontWeight.w500,
                  ),
                  textAlign: TextAlign.center,
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMealSection(String meal, BuildContext context) {
    final bool isMealLocked = _isMealLocked(meal);
    final bool isExpanded = _expandedMeals[meal] ?? false;
    final List<LoggedMeal> mealLogs = _loggedMeals[meal] ?? [];

    Color mealColor;
    IconData mealIcon;

    switch (meal) {
      case 'Breakfast':
        mealColor = const Color.fromARGB(255, 249, 179, 0);
        mealIcon = Icons.wb_sunny_outlined;
        break;
      case 'Lunch':
        mealColor = const Color.fromARGB(255, 140, 112, 85);
        mealIcon = Icons.cloud_circle;
        break;
      case 'Dinner':
        mealColor = const Color.fromARGB(255, 0, 62, 96);
        mealIcon = Icons.nights_stay_outlined;
        break;
      default:
        mealColor = Colors.white;
        mealIcon = Icons.restaurant;
    }

    return Container(
      width: double.infinity,
      margin: EdgeInsets.symmetric(
        vertical:
            ScalingUtils.screenHeight * ScalingUtils.scaledSmallSpacingFactor,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(ScalingUtils.screenWidth * 0.04),
        gradient: RadialGradient(
          radius: 1.2,
          center: Alignment.center,
          stops: [0.6, 1.0],
          colors: [
            isMealLocked
                ? mealColor.withOpacity(0.01)
                : mealColor.withOpacity(1),
            isMealLocked
                ? mealColor.withOpacity(0.01)
                : mealColor.withOpacity(0.1),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: isMealLocked
                ? mealColor.withOpacity(0.1)
                : mealColor.withOpacity(0.5),
            blurRadius: 9,
            spreadRadius: 4,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Container(
        padding: EdgeInsets.all(
          ScalingUtils.screenWidth * ScalingUtils.scaledCardPaddingFactor,
        ),
        margin: EdgeInsets.all(
          ScalingUtils.screenWidth *
              ScalingUtils.scaledSidePaddingFactor *
              0.25,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(ScalingUtils.screenWidth * 0.03),
          gradient: const RadialGradient(
            colors: [
              Color.fromARGB(255, 227, 227, 227),
              Color.fromARGB(255, 255, 255, 255),
              Color.fromARGB(255, 255, 255, 255),
            ],
            radius: 1.8,
            center: Alignment.center,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: mealLogs.isNotEmpty
                        ? () => _toggleMealExpansion(meal)
                        : null,
                    child: Row(
                      children: [
                        Container(
                          padding: EdgeInsets.all(
                            ScalingUtils.screenWidth *
                                ScalingUtils.scaledSidePaddingFactor *
                                0.25,
                          ),
                          decoration: BoxDecoration(
                            color: mealColor.withOpacity(0.3),
                            borderRadius: BorderRadius.circular(
                              ScalingUtils.screenWidth * 0.03,
                            ),
                          ),
                          child: Icon(
                            mealIcon,
                            size:
                                ScalingUtils.screenWidth *
                                ScalingUtils.scaledMealIconSizeFactor *
                                0.7,
                            color: isMealLocked ? Colors.white : mealColor,
                          ),
                        ),
                        SizedBox(
                          width:
                              ScalingUtils.screenWidth *
                              ScalingUtils.scaledSidePaddingFactor *
                              0.5,
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    meal,
                                    style: GoogleFonts.poppins(
                                      fontSize:
                                          ScalingUtils.getResponsiveFontSize(
                                            18,
                                          ),
                                      fontWeight: FontWeight.w700,
                                      color: isMealLocked
                                          ? mealColor.withOpacity(0.2)
                                          : mealColor,
                                    ),
                                  ),
                                  if (isMealLocked)
                                    Padding(
                                      padding: EdgeInsets.only(
                                        left:
                                            ScalingUtils.screenWidth *
                                            ScalingUtils
                                                .scaledSidePaddingFactor *
                                            0.25,
                                      ),
                                      child: Icon(
                                        Icons.lock,
                                        size:
                                            ScalingUtils.getResponsiveFontSize(
                                              15,
                                            ),
                                        color: const Color.fromARGB(
                                          255,
                                          91,
                                          91,
                                          91,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              Row(
                                children: [
                                  Text(
                                    _getMealTimeRange(meal),
                                    style: GoogleFonts.poppins(
                                      fontSize:
                                          ScalingUtils.getResponsiveFontSize(
                                            15,
                                          ),
                                      color: isMealLocked
                                          ? Colors.grey[400]
                                          : Colors.grey[600],
                                    ),
                                  ),
                                  if (mealLogs.isNotEmpty) ...[
                                    SizedBox(
                                      width:
                                          ScalingUtils.screenWidth *
                                          ScalingUtils.scaledSidePaddingFactor *
                                          0.25,
                                    ),
                                    Container(
                                      padding: EdgeInsets.symmetric(
                                        horizontal:
                                            ScalingUtils.screenWidth *
                                            ScalingUtils
                                                .scaledSidePaddingFactor *
                                            0.2,
                                        vertical:
                                            ScalingUtils.screenHeight *
                                            ScalingUtils
                                                .scaledSmallSpacingFactor,
                                      ),
                                      decoration: BoxDecoration(
                                        color: mealColor.withOpacity(0.2),
                                        borderRadius: BorderRadius.circular(
                                          ScalingUtils.screenWidth * 0.02,
                                        ),
                                      ),
                                      child: Text(
                                        '${mealLogs.length} logged',
                                        style: GoogleFonts.poppins(
                                          fontSize:
                                              ScalingUtils.getResponsiveFontSize(
                                                13,
                                              ),
                                          color: mealColor,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(
              height:
                  ScalingUtils.screenHeight *
                  ScalingUtils.scaledMediumSpacingFactor,
            ),
            if (!isMealLocked && mealLogs.isEmpty) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildMealStatusOption(
                    meal,
                    'eaten',
                    'Eaten',
                    Icons.check_circle,
                    Colors.green,
                    context,
                  ),
                  Container(
                    width: 1,
                    height: ScalingUtils.screenHeight * 0.05,
                    color: Colors.grey[500],
                  ),
                  _buildMealStatusOption(
                    meal,
                    'skipped',
                    'Skipped',
                    Icons.cancel,
                    Colors.red,
                    context,
                  ),
                ],
              ),
              SizedBox(
                height:
                    ScalingUtils.screenHeight *
                    ScalingUtils.scaledSmallSpacingFactor,
              ),
            ] else if (isMealLocked) ...[
              Text(
                'Meal logging locked until tomorrow',
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(14),
                  color: Colors.grey[600],
                  fontStyle: FontStyle.italic,
                ),
              ),
              SizedBox(
                height:
                    ScalingUtils.screenHeight *
                    ScalingUtils.scaledSmallSpacingFactor,
              ),
            ],
            if (mealLogs.isNotEmpty && !isMealLocked) ...[
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: GestureDetector(
                      onTap: () => _toggleMealExpansion(meal),
                      child: Container(
                        padding: EdgeInsets.all(
                          ScalingUtils.screenWidth *
                              ScalingUtils.scaledCardPaddingFactor,
                        ),
                        decoration: BoxDecoration(
                          color: mealColor.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(
                            ScalingUtils.screenWidth * 0.02,
                          ),
                          border: Border.all(color: mealColor.withOpacity(0.3)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.list_alt,
                                  size: ScalingUtils.getResponsiveFontSize(15),
                                  color: mealColor,
                                ),
                                SizedBox(
                                  width:
                                      ScalingUtils.screenWidth *
                                      ScalingUtils.scaledSidePaddingFactor *
                                      0.25,
                                ),
                                Text(
                                  'View ${mealLogs.length} meals',
                                  style: GoogleFonts.poppins(
                                    fontSize:
                                        ScalingUtils.getResponsiveFontSize(15),
                                    color: mealColor,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            AnimatedRotation(
                              duration: const Duration(milliseconds: 300),
                              turns: isExpanded ? 0.5 : 0,
                              child: Icon(
                                Icons.expand_more,
                                size: ScalingUtils.getResponsiveFontSize(15),
                                color: mealColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width:
                        ScalingUtils.screenWidth *
                        ScalingUtils.scaledSidePaddingFactor *
                        0.25,
                  ),
                  Expanded(
                    flex: 1,
                    child: GestureDetector(
                      onTap: () => _promptMealLogging(meal),
                      child: Container(
                        padding: EdgeInsets.all(
                          ScalingUtils.screenWidth *
                              ScalingUtils.scaledCardPaddingFactor,
                        ),
                        decoration: BoxDecoration(
                          color: mealColor,
                          borderRadius: BorderRadius.circular(
                            ScalingUtils.screenWidth * 0.02,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.add,
                              size: ScalingUtils.getResponsiveFontSize(15),
                              color: Colors.white,
                            ),
                            SizedBox(
                              width:
                                  ScalingUtils.screenWidth *
                                  ScalingUtils.scaledSmallSpacingFactor,
                            ),
                            Text(
                              'Log Meal',
                              style: GoogleFonts.poppins(
                                fontSize: ScalingUtils.getResponsiveFontSize(
                                  15,
                                ),
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(
                height:
                    ScalingUtils.screenHeight *
                    ScalingUtils.scaledSmallSpacingFactor,
              ),
            ],
            AnimatedContainer(
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeInOut,
              height: isExpanded && mealLogs.isNotEmpty
                  ? ScalingUtils.screenHeight * 0.3
                  : 0,
              clipBehavior: Clip.hardEdge,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(
                  ScalingUtils.screenWidth * 0.02,
                ),
                color: Colors.transparent,
              ),
              child: isExpanded && mealLogs.isNotEmpty
                  ? Column(
                      children: [
                        Divider(color: Colors.grey[300]),
                        SizedBox(
                          height:
                              ScalingUtils.screenHeight *
                              ScalingUtils.scaledSmallSpacingFactor,
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Logged Meals (${mealLogs.length})',
                              style: GoogleFonts.poppins(
                                fontSize: ScalingUtils.getResponsiveFontSize(
                                  16,
                                ),
                                fontWeight: FontWeight.w600,
                                color: mealColor,
                              ),
                            ),
                            GestureDetector(
                              onTap: () => _toggleMealExpansion(meal),
                              child: Text(
                                'Tap to collapse',
                                style: GoogleFonts.poppins(
                                  fontSize: ScalingUtils.getResponsiveFontSize(
                                    14,
                                  ),
                                  color: Colors.grey[500],
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(
                          height:
                              ScalingUtils.screenHeight *
                              ScalingUtils.scaledSmallSpacingFactor,
                        ),
                        Expanded(
                          child: Scrollbar(
                            thumbVisibility: true,
                            child: ListView.separated(
                              padding: EdgeInsets.all(
                                ScalingUtils.screenWidth *
                                    ScalingUtils.scaledSidePaddingFactor *
                                    0.25,
                              ),
                              shrinkWrap: true,
                              physics: const AlwaysScrollableScrollPhysics(),
                              itemCount: mealLogs.length,
                              separatorBuilder: (context, index) => SizedBox(
                                height:
                                    ScalingUtils.screenHeight *
                                    ScalingUtils.scaledSmallSpacingFactor,
                              ),
                              itemBuilder: (context, index) {
                                return _buildLoggedMealCard(
                                  mealLogs[index],
                                  mealColor,
                                  context,
                                );
                              },
                            ),
                          ),
                        ),
                        SizedBox(
                          height:
                              ScalingUtils.screenHeight *
                              ScalingUtils.scaledSmallSpacingFactor,
                        ),
                      ],
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSmartSuggestions(BuildContext context) {
    return SmartSuggestionsWidget(
      key: _suggestionsKey,
      loggedMeals: _loggedMeals,
      mealStatus: mealStatus,
      refreshKey: _refreshCounter.toString(),
    );
  }

  Widget _buildMentalHealth(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(
        ScalingUtils.screenWidth * ScalingUtils.scaledCardPaddingFactor,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(ScalingUtils.screenWidth * 0.05),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.fromARGB(255, 251, 240, 255),
            Color.fromARGB(255, 245, 230, 255),
            Color.fromARGB(255, 248, 240, 255),
          ],
          stops: [0.0, 0.5, 1.0],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color.fromARGB(255, 114, 33, 243).withOpacity(0.1),
            spreadRadius: 3,
            blurRadius: 6,
            offset: const Offset(2, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.psychology_outlined,
                size:
                    ScalingUtils.screenWidth *
                    ScalingUtils.scaledMealIconSizeFactor *
                    0.6,
                color: const Color.fromARGB(255, 215, 84, 255),
              ),
              SizedBox(
                width:
                    ScalingUtils.screenWidth *
                    ScalingUtils.scaledSidePaddingFactor *
                    0.4,
              ),
              Text(
                "How's the day been",
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(16),
                  fontWeight: FontWeight.w600,
                  color: const Color.fromARGB(255, 134, 76, 184),
                ),
              ),
            ],
          ),
          SizedBox(
            height:
                ScalingUtils.screenHeight *
                ScalingUtils.scaledMediumSpacingFactor,
          ),
          Text(
            'How are you feeling?',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(16),
              color: const Color.fromARGB(255, 183, 125, 234),
            ),
          ),
          SizedBox(
            height:
                ScalingUtils.screenHeight *
                ScalingUtils.scaledMediumSpacingFactor,
          ),
          Wrap(
            spacing:
                ScalingUtils.screenWidth *
                ScalingUtils.scaledSidePaddingFactor *
                0.4,
            runSpacing:
                ScalingUtils.screenWidth *
                ScalingUtils.scaledSidePaddingFactor *
                0.4,
            children: [
              _buildMinimalEmotionOption('😊', 'Good', context),
              _buildMinimalEmotionOption('😐', 'Okay', context),
              _buildMinimalEmotionOption('😔', 'Down', context),
              _buildMinimalEmotionOption('😴', 'Tired', context),
              _buildMinimalEmotionOption('😰', 'Anxious', context),
              _buildMinimalEmotionOption('😡', 'Frustrated', context),
            ],
          ),
          SizedBox(
            height:
                ScalingUtils.screenHeight *
                ScalingUtils.scaledMediumSpacingFactor,
          ),
          _buildTodayMoodIndicator(context),
          SizedBox(
            height:
                ScalingUtils.screenHeight *
                ScalingUtils.scaledMediumSpacingFactor,
          ),
          Row(
            children: [
              Icon(
                Icons.favorite_border,
                size: ScalingUtils.getResponsiveFontSize(15),
                color: const Color.fromARGB(255, 60, 0, 120),
              ),
              SizedBox(
                width:
                    ScalingUtils.screenWidth *
                    ScalingUtils.scaledSidePaddingFactor *
                    0.25,
              ),
              Expanded(
                child: Text(
                  'Remember to take a deep breath',
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(14),
                    color: const Color.fromARGB(255, 60, 0, 120),
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMinimalEmotionOption(
    String emoji,
    String label,
    BuildContext context,
  ) {
    final hasLoggedToday = _todayMoodData.isNotEmpty;

    return GestureDetector(
      onTap: hasLoggedToday ? null : () => _logMoodCheck(label),
      child: Opacity(
        opacity: hasLoggedToday ? 0.6 : 1.0,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal:
                ScalingUtils.screenWidth *
                ScalingUtils.scaledSidePaddingFactor *
                0.4,
            vertical:
                ScalingUtils.screenWidth *
                ScalingUtils.scaledCardPaddingFactor *
                0.6,
          ),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(
              ScalingUtils.screenWidth * 0.05,
            ),
            border: Border.all(color: Colors.grey[200]!),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                emoji,
                style: TextStyle(
                  fontSize:
                      ScalingUtils.screenWidth *
                      ScalingUtils.scaledMealIconSizeFactor *
                      0.5,
                ),
              ),
              SizedBox(
                width:
                    ScalingUtils.screenWidth *
                    ScalingUtils.scaledSidePaddingFactor *
                    0.25,
              ),
              Text(
                label,
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(14),
                  color: const Color.fromARGB(255, 47, 47, 47),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTodayMoodIndicator(BuildContext context) {
    if (_todayMoodData.isEmpty) return const SizedBox.shrink();

    final mood = _todayMoodData['mood'] ?? '';
    final timestampStr = _todayMoodData['timestamp'];
    final timestamp = timestampStr != null && timestampStr.isNotEmpty
        ? DateTime.parse(timestampStr)
        : null;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal:
            ScalingUtils.screenWidth *
            ScalingUtils.scaledSidePaddingFactor *
            0.4,
        vertical:
            ScalingUtils.screenHeight *
            ScalingUtils.scaledButtonHeightFactor *
            0.3,
      ),
      decoration: BoxDecoration(
        color: Colors.green[50],
        borderRadius: BorderRadius.circular(ScalingUtils.screenWidth * 0.02),
        border: Border.all(color: Colors.green[200]!),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.check_circle,
            size: ScalingUtils.getResponsiveFontSize(10),
            color: Colors.green[700],
          ),
          SizedBox(
            width:
                ScalingUtils.screenWidth *
                ScalingUtils.scaledSidePaddingFactor *
                0.25,
          ),
          Text(
            'Today: ${_getEmojiForMood(mood)} $mood',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(14),
              color: Colors.green[700],
              fontWeight: FontWeight.w500,
            ),
          ),
          if (timestamp != null) ...[
            SizedBox(
              width:
                  ScalingUtils.screenWidth *
                  ScalingUtils.scaledSidePaddingFactor *
                  0.25,
            ),
            Text(
              'at ${DateFormat('hh:mm a').format(timestamp)}',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(13),
                color: Colors.green[600],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMealSectionsColumn(BuildContext context) {
    return Column(
      children: [
        _buildMealSection('Breakfast', context),
        SizedBox(
          height:
              ScalingUtils.screenHeight * ScalingUtils.scaledSmallSpacingFactor,
        ),
        _buildMealSection('Lunch', context),
        SizedBox(
          height:
              ScalingUtils.screenHeight * ScalingUtils.scaledSmallSpacingFactor,
        ),
        _buildMealSection('Dinner', context),
      ],
    );
  }

  Widget _buildMealStatusOption(
    String meal,
    String status,
    String label,
    IconData icon,
    Color color,
    BuildContext context,
  ) {
    final bool isSelected = mealStatus[meal] == status;
    final List<LoggedMeal> mealLogs = _loggedMeals[meal] ?? [];
    final bool hasLoggedMeals = mealLogs.isNotEmpty;

    return GestureDetector(
      onTap: () {
        if (hasLoggedMeals) {
          _showSnackBar(
            'Cannot change status - meals already logged for $meal',
            isError: false,
            isWarning: true,
          );
          return;
        }

        if (status == 'eaten') {
          _promptMealLogging(meal);
        } else {
          _updateMealStatus(meal, status);
        }
      },
      child: Opacity(
        opacity: hasLoggedMeals ? 0.5 : 1.0,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal:
                ScalingUtils.screenWidth *
                ScalingUtils.scaledSidePaddingFactor *
                0.5,
            vertical:
                ScalingUtils.screenHeight *
                ScalingUtils.scaledButtonHeightFactor *
                0.2,
          ),
          decoration: BoxDecoration(
            color: isSelected
                ? color.withOpacity(0.2)
                : const Color.fromARGB(255, 228, 228, 228),
            borderRadius: BorderRadius.circular(
              ScalingUtils.screenWidth * 0.01,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size:
                    ScalingUtils.screenWidth *
                    ScalingUtils.scaledMealIconSizeFactor *
                    0.6,
                color: isSelected ? color : Colors.black,
              ),
              SizedBox(
                height:
                    ScalingUtils.screenHeight *
                    ScalingUtils.scaledSmallSpacingFactor,
              ),
              Text(
                label,
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(14),
                  color: isSelected ? color : Colors.grey[700],
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLoggedMealCard(
    LoggedMeal meal,
    Color mealColor,
    BuildContext context,
  ) {
    final randomIndex = _getStableRandomIndex(
      meal.id,
      _defaultMealImages.length,
    );
    final randomDefaultImage = _defaultMealImages[randomIndex];
    final Map<String, String> parsedMeal = _parseMealDescription(
      meal.description,
    );

    final double cardHeight = ScalingUtils.screenHeight * 0.17;
    final double imageWidth = cardHeight * 2 / 3;
    final double imageHeight = cardHeight;

    return Container(
      width: double.infinity,
      height: cardHeight,
      margin: EdgeInsets.only(
        bottom:
            ScalingUtils.screenHeight * ScalingUtils.scaledSmallSpacingFactor,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(ScalingUtils.screenWidth * 0.03),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: imageWidth,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(ScalingUtils.screenWidth * 0.03),
                bottomLeft: Radius.circular(ScalingUtils.screenWidth * 0.03),
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(ScalingUtils.screenWidth * 0.03),
                bottomLeft: Radius.circular(ScalingUtils.screenWidth * 0.03),
              ),
              child: meal.imagePath != null
                  ? Image.file(
                      File(meal.imagePath!),
                      fit: BoxFit.fitHeight,
                      width: imageWidth,
                      height: imageHeight,
                      errorBuilder: (context, error, stackTrace) {
                        return Image.asset(
                          randomDefaultImage,
                          fit: BoxFit.fitWidth,
                          width: imageWidth,
                          height: imageHeight,
                        );
                      },
                    )
                  : Image.asset(
                      randomDefaultImage,
                      fit: BoxFit.fitWidth,
                      width: imageWidth,
                      height: imageHeight,
                    ),
            ),
          ),
          Expanded(
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal:
                    ScalingUtils.screenWidth *
                    ScalingUtils.scaledSidePaddingFactor *
                    0.3,
                vertical:
                    ScalingUtils.screenHeight *
                    ScalingUtils.scaledSmallSpacingFactor *
                    2.5,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: ScalingUtils.screenWidth * 0.03,
                          vertical: ScalingUtils.screenHeight * 0.004,
                        ),
                        decoration: BoxDecoration(
                          color: mealColor.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(
                            ScalingUtils.screenWidth * 0.015,
                          ),
                          border: Border.all(color: mealColor.withOpacity(0.3)),
                        ),
                        child: Center(
                          child: Text(
                            meal.mealType,
                            style: GoogleFonts.poppins(
                              fontSize: ScalingUtils.getResponsiveFontSize(11),
                              color: mealColor,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      Container(
                        width: ScalingUtils.screenWidth * 0.07,
                        height: ScalingUtils.screenWidth * 0.07,
                        decoration: BoxDecoration(
                          color: const Color.fromARGB(
                            255,
                            233,
                            96,
                            17,
                          ).withOpacity(0.1),
                          shape: BoxShape.circle,
                        ),
                        child: IconButton(
                          onPressed: () => _shareMealToCommunity(meal),
                          icon: Icon(
                            Icons.share,
                            size: ScalingUtils.getResponsiveFontSize(16),
                            color: const Color.fromARGB(255, 233, 96, 17),
                          ),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                      ),
                    ],
                  ),
                  Expanded(
                    child: Container(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        parsedMeal['title'] ?? 'Meal',
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(14),
                          fontWeight: FontWeight.w600,
                          color: Colors.grey[900],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (parsedMeal['description']?.isNotEmpty == true)
                    Expanded(
                      flex: 2,
                      child: Container(
                        alignment: Alignment.topLeft,
                        child: Text(
                          parsedMeal['description']!,
                          style: GoogleFonts.poppins(
                            fontSize: ScalingUtils.getResponsiveFontSize(12),
                            color: Colors.grey[600],
                            height: 1.2,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (parsedMeal['drink']?.isNotEmpty == true)
                        Flexible(
                          child: Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: ScalingUtils.screenWidth * 0.02,
                              vertical: ScalingUtils.screenHeight * 0.002,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.blue[50],
                              borderRadius: BorderRadius.circular(
                                ScalingUtils.screenWidth * 0.01,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.local_drink,
                                  size: ScalingUtils.getResponsiveFontSize(10),
                                  color: Colors.blue[600],
                                ),
                                SizedBox(
                                  width:
                                      ScalingUtils.screenWidth *
                                      ScalingUtils.scaledSmallSpacingFactor *
                                      0.2,
                                ),
                                Flexible(
                                  child: Text(
                                    parsedMeal['drink']!
                                        .replaceAll('with ', '')
                                        .replaceAll('[', '')
                                        .replaceAll(']', ''),
                                    style: GoogleFonts.poppins(
                                      fontSize:
                                          ScalingUtils.getResponsiveFontSize(
                                            10,
                                          ),
                                      color: Colors.blue[600],
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      Text(
                        DateFormat('HH:mm').format(meal.timestamp),
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(12),
                          color: Colors.grey[500],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MealLoggingWizardContent extends StatefulWidget {
  final String mealType;
  final String? imagePath;
  final Future<void> Function({
    required String meal,
    required String behavior,
    String? mealId,
    DateTime? timestamp,
  })
  recordMealBehavior;
  final VoidCallback? onMealLogged;

  const _MealLoggingWizardContent({
    required this.mealType,
    required this.imagePath,
    required this.recordMealBehavior,
    this.onMealLogged,
  });

  @override
  State<_MealLoggingWizardContent> createState() =>
      _MealLoggingWizardContentState();
}

class _MealLoggingWizardContentState extends State<_MealLoggingWizardContent> {
  bool _shouldShareToCommunity = false;
  final Map<String, List<Map<String, dynamic>>> mealPresets = {
    'Breakfast': [
      {
        'name': 'Light Breakfast',
        'description': 'Cereal with milk, toast with jam',
        'icon': '🥣',
      },
      {
        'name': 'Medium Breakfast',
        'description': 'Eggs, toast, fruit',
        'icon': '🍳',
      },
      {
        'name': 'Heavy Breakfast',
        'description': 'Full English breakfast',
        'icon': '🥓',
      },
      {
        'name': 'Quick Breakfast',
        'description': 'Smoothie or protein bar',
        'icon': '🥤',
      },
    ],
    'Lunch': [
      {
        'name': 'Light Lunch',
        'description': 'Salad with protein',
        'icon': '🥗',
      },
      {
        'name': 'Medium Lunch',
        'description': 'Sandwich with side',
        'icon': '🥪',
      },
      {
        'name': 'Heavy Lunch',
        'description': 'Full meal with rice/protein',
        'icon': '🍛',
      },
      {'name': 'Soup Lunch', 'description': 'Soup with bread', 'icon': '🍲'},
    ],
    'Dinner': [
      {
        'name': 'Light Dinner',
        'description': 'Soup, salad, or light protein',
        'icon': '🥣',
      },
      {
        'name': 'Medium Dinner',
        'description': 'Balanced meal with protein & carbs',
        'icon': '🍽️',
      },
      {'name': 'Heavy Dinner', 'description': 'Full course meal', 'icon': '🍖'},
      {
        'name': 'Quick Dinner',
        'description': 'Leftovers or simple meal',
        'icon': '🍕',
      },
    ],
  };

  final List<Map<String, dynamic>> drinkOptions = [
    {'name': 'No Drink', 'icon': '🚫'},
    {'name': 'Water', 'icon': '💧'},
    {'name': 'Tea/Coffee', 'icon': '☕'},
    {'name': 'Juice', 'icon': '🧃'},
    {'name': 'Soda', 'icon': '🥤'},
    {'name': 'Smoothie', 'icon': '🥤'},
    {'name': 'Other', 'icon': '🥤'},
  ];

  String? selectedDrink;
  String? selectedMealType;
  bool showCustomDrinkInput = false;

  TextEditingController titleController = TextEditingController();
  TextEditingController descriptionController = TextEditingController();
  TextEditingController customDrinkController = TextEditingController();

  final FocusNode titleFocusNode = FocusNode();
  final FocusNode descriptionFocusNode = FocusNode();
  final FocusNode drinkFocusNode = FocusNode();
  final ScrollController scrollController = ScrollController();

  String _cachedDescription = '';
  Map<String, String> _cachedParsedMeal = {
    'title': '',
    'description': '',
    'drink': '',
  };

  @override
  void initState() {
    super.initState();
    titleController.addListener(_updateCachedValues);
    descriptionController.addListener(_updateCachedValues);
    customDrinkController.addListener(_updateCachedValues);
    _setupAutoScroll();
  }

  @override
  void dispose() {
    titleController.dispose();
    descriptionController.dispose();
    customDrinkController.dispose();
    titleFocusNode.dispose();
    descriptionFocusNode.dispose();
    drinkFocusNode.dispose();
    scrollController.dispose();
    super.dispose();
  }

  void _updateCachedValues() {
    final newDescription = _buildFinalDescription();
    final newParsedMeal = _parseMealDescription(newDescription);

    if (newDescription != _cachedDescription) {
      setState(() {
        _cachedDescription = newDescription;
        _cachedParsedMeal = newParsedMeal;
      });
    }
  }

  void _applyMealPreset(Map<String, dynamic> preset) {
    setState(() {
      titleController.text = preset['name'];
      descriptionController.text = preset['description'];
      selectedMealType = preset['name'];
    });
  }

  void _applyDrinkPreset(Map<String, dynamic> drink) {
    setState(() {
      if (drink['name'] == 'Other') {
        showCustomDrinkInput = true;
        selectedDrink = null;
        customDrinkController.clear();
      } else if (drink['name'] == 'No Drink') {
        showCustomDrinkInput = false;
        selectedDrink = null;
        customDrinkController.clear();
      } else {
        showCustomDrinkInput = false;
        selectedDrink = drink['name'];
        customDrinkController.clear();
      }
    });
  }

  void _clearDrink() {
    setState(() {
      selectedDrink = null;
      showCustomDrinkInput = false;
      customDrinkController.clear();
    });
  }

  String _buildFinalDescription() {
    String mealDescription = '';

    if (titleController.text.isNotEmpty &&
        descriptionController.text.isNotEmpty) {
      mealDescription =
          '${titleController.text}: ${descriptionController.text}';
    } else if (titleController.text.isNotEmpty) {
      mealDescription = titleController.text;
    } else if (descriptionController.text.isNotEmpty) {
      mealDescription = descriptionController.text;
    } else if (selectedMealType != null) {
      mealDescription = _getPresetDescription(selectedMealType!);
    } else {
      mealDescription = '${widget.mealType} Meal';
    }

    String finalDescription = mealDescription;

    if (selectedDrink != null && selectedDrink!.isNotEmpty) {
      if (selectedDrink == 'Other' && customDrinkController.text.isNotEmpty) {
        finalDescription =
            '$mealDescription with [${customDrinkController.text.trim()}]';
      } else if (selectedDrink != 'No Drink' && selectedDrink != 'Other') {
        finalDescription = '$mealDescription with [$selectedDrink]';
      }
    }

    return finalDescription;
  }

  String _getPresetDescription(String mealType) {
    final preset = mealPresets[widget.mealType]?.firstWhere(
      (p) => p['name'] == mealType,
      orElse: () => {'description': '${widget.mealType} Meal'},
    );
    return preset?['description'] ?? '${widget.mealType} Meal';
  }

  Map<String, String> _parseMealDescription(String description) {
    final hasWith = description.toLowerCase().contains(' with ');
    final hasColon = description.contains(':');

    if (!hasWith && !hasColon) {
      return {'title': description, 'description': '', 'drink': ''};
    }

    String title = '';
    String desc = '';
    String drink = '';

    if (hasWith) {
      final withIndex = description.toLowerCase().indexOf(' with ');
      final mainPart = description.substring(0, withIndex);
      drink = 'with ${description.substring(withIndex + 6)}';

      if (mainPart.contains(':')) {
        final colonIndex = mainPart.indexOf(':');
        title = mainPart.substring(0, colonIndex).trim();
        desc = mainPart.substring(colonIndex + 1).trim();
      } else {
        title = mainPart.trim();
      }
    } else if (hasColon) {
      final colonIndex = description.indexOf(':');
      title = description.substring(0, colonIndex).trim();
      desc = description.substring(colonIndex + 1).trim();
    }

    return {'title': title, 'description': desc, 'drink': drink};
  }

  void _setupAutoScroll() {
    void addFocusListener(FocusNode focusNode) {
      focusNode.addListener(() {
        if (focusNode.hasFocus) {
          Future.delayed(const Duration(milliseconds: 300), () {
            final context = focusNode.context;
            if (context != null) {
              Scrollable.ensureVisible(
                context,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOut,
                alignment: 0.1,
              );
            }
          });
        }
      });
    }

    addFocusListener(titleFocusNode);
    addFocusListener(descriptionFocusNode);
    addFocusListener(drinkFocusNode);
  }

  Future<void> _saveLoggedMeal() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final mealId = DateTime.now().millisecondsSinceEpoch.toString();

      final loggedMeal = LoggedMeal(
        id: mealId,
        mealType: widget.mealType,
        imagePath: widget.imagePath,
        description: _cachedDescription.isNotEmpty
            ? _cachedDescription
            : '${widget.mealType} Meal',
        timestamp: DateTime.now(),
        protein: 0.0,
        carbs: 0.0,
        fats: 0.0,
      );

      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('loggedMeals')
          .doc(mealId)
          .set(loggedMeal.toMap());

      await widget.recordMealBehavior(
        meal: widget.mealType,
        behavior: 'logged',
        mealId: mealId,
        timestamp: DateTime.now(),
      );

      if (_shouldShareToCommunity) {
        final communityService = CommunityService();
        final userName = await UserService.getDisplayName(user.uid);

        String shareMessage =
            "I just logged my ${widget.mealType.toLowerCase()}: ${_cachedDescription.isNotEmpty ? _cachedDescription : '${widget.mealType} Meal'}";

        await communityService.createPost(
          user.uid,
          shareMessage,
          userName ?? 'User',
          mealType: widget.mealType,
          mealImagePath: widget.imagePath,
        );
      }

      Navigator.pop(context);

      if (widget.onMealLogged != null) {
        widget.onMealLogged!();
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${widget.mealType} logged successfully!${_shouldShareToCommunity ? ' Shared to community!' : ''}',
          ),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      debugPrint('Error saving meal: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to save meal log: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Widget _buildLoggingTextField({
    required String label,
    required String hint,
    required TextEditingController controller,
    required FocusNode focusNode,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey[300]!),
          ),
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            decoration: InputDecoration(
              hintText: hint,
              border: InputBorder.none,
              hintStyle: GoogleFonts.poppins(color: Colors.grey[500]),
            ),
            style: GoogleFonts.poppins(),
            maxLines: 2,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final keyboardHeight = MediaQuery.of(context).viewInsets.bottom;
    final screenHeight = MediaQuery.of(context).size.height;
    ScalingUtils.initializeWithContext(context);

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      behavior: HitTestBehavior.translucent,
      child: Container(
        height: screenHeight * 0.95,
        padding: EdgeInsets.only(
          top: 20,
          left: 20,
          right: 20,
          bottom: keyboardHeight > 0 ? keyboardHeight + 20 : 20,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(20),
            topRight: Radius.circular(20),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Log ${widget.mealType}',
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(12),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Text(
              'Simply press and we\'ll write it for you!',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(12),
                color: const Color.fromARGB(255, 96, 96, 96),
                fontStyle: FontStyle.italic,
                fontWeight: FontWeight.w400,
              ),
            ),
            const SizedBox(height: 8),
            Container(width: double.infinity, height: 1, color: Colors.grey),
            const SizedBox(height: 8),
            Expanded(
              child: SingleChildScrollView(
                controller: scrollController,
                physics: const ClampingScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: screenHeight * 0.7,
                    maxHeight: screenHeight * 1.2,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.imagePath != null)
                        Container(
                          width: double.infinity,
                          height: 150,
                          margin: const EdgeInsets.only(bottom: 20),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            image: DecorationImage(
                              image: FileImage(File(widget.imagePath!)),
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8F9FA),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey[300]!),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.lightbulb_outline,
                                  size: 18,
                                  color: Colors.orange[700],
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Choose a meal type:',
                                  style: GoogleFonts.poppins(
                                    fontSize:
                                        ScalingUtils.getResponsiveFontSize(12),
                                    fontWeight: FontWeight.w600,
                                    color: Colors.grey[800],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                ...mealPresets[widget.mealType]!.map((preset) {
                                  bool isSelected =
                                      selectedMealType == preset['name'];
                                  return GestureDetector(
                                    onTap: () => _applyMealPreset(preset),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? const Color(
                                                0xFFFF7B39,
                                              ).withOpacity(0.2)
                                            : Colors.white,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: isSelected
                                              ? const Color(0xFFFF7B39)
                                              : Colors.grey[300]!,
                                          width: isSelected ? 2 : 1,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            preset['icon'],
                                            style: const TextStyle(
                                              fontSize: 16,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                preset['name'],
                                                style: GoogleFonts.poppins(
                                                  fontSize:
                                                      ScalingUtils.getResponsiveFontSize(
                                                        12,
                                                      ),
                                                  fontWeight: FontWeight.w600,
                                                  color: isSelected
                                                      ? const Color(0xFFFF7B39)
                                                      : Colors.grey[800],
                                                ),
                                              ),
                                              Text(
                                                preset['description'],
                                                style: GoogleFonts.poppins(
                                                  fontSize:
                                                      ScalingUtils.getResponsiveFontSize(
                                                        12,
                                                      ),
                                                  color: isSelected
                                                      ? const Color(
                                                          0xFFFF7B39,
                                                        ).withOpacity(0.8)
                                                      : Colors.grey[600],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }),
                                GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      selectedMealType = null;
                                      titleController.clear();
                                      descriptionController.clear();
                                    });
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: selectedMealType == null
                                          ? const Color(
                                              0xFFFF7B39,
                                            ).withOpacity(0.2)
                                          : Colors.white,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: selectedMealType == null
                                            ? const Color(0xFFFF7B39)
                                            : Colors.grey[300]!,
                                        width: selectedMealType == null ? 2 : 1,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text(
                                          '➕',
                                          style: TextStyle(fontSize: 16),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Other',
                                          style: GoogleFonts.poppins(
                                            fontSize:
                                                ScalingUtils.getResponsiveFontSize(
                                                  12,
                                                ),
                                            fontWeight: FontWeight.w600,
                                            color: selectedMealType == null
                                                ? const Color(0xFFFF7B39)
                                                : Colors.grey[800],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0F8FF),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.blue[100]!),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.local_drink_outlined,
                                      size: 18,
                                      color: Colors.blue[700],
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Add a drink (optional):',
                                      style: GoogleFonts.poppins(
                                        fontSize:
                                            ScalingUtils.getResponsiveFontSize(
                                              12,
                                            ),
                                        fontWeight: FontWeight.w600,
                                        color: Colors.grey[800],
                                      ),
                                    ),
                                  ],
                                ),
                                if (selectedDrink != null)
                                  TextButton(
                                    onPressed: _clearDrink,
                                    child: Text(
                                      'Clear',
                                      style: GoogleFonts.poppins(
                                        fontSize:
                                            ScalingUtils.getResponsiveFontSize(
                                              12,
                                            ),
                                        color: Colors.blue,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: drinkOptions.map((drink) {
                                  bool isSelected =
                                      selectedDrink == drink['name'] ||
                                      (drink['name'] == 'Other' &&
                                          showCustomDrinkInput);
                                  return GestureDetector(
                                    onTap: () => _applyDrinkPreset(drink),
                                    child: Container(
                                      margin: const EdgeInsets.only(right: 8),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? Colors.blue.withOpacity(0.2)
                                            : Colors.white,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: isSelected
                                              ? Colors.blue
                                              : Colors.grey[300]!,
                                          width: isSelected ? 2 : 1,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            drink['icon'],
                                            style: const TextStyle(
                                              fontSize: 16,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            drink['name'],
                                            style: GoogleFonts.poppins(
                                              fontSize:
                                                  ScalingUtils.getResponsiveFontSize(
                                                    12,
                                                  ),
                                              fontWeight: FontWeight.w500,
                                              color: isSelected
                                                  ? Colors.blue
                                                  : Colors.grey[800],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                            if (showCustomDrinkInput) ...[
                              const SizedBox(height: 12),
                              _buildLoggingTextField(
                                label: 'Custom Drink',
                                hint: 'Enter your drink...',
                                controller: customDrinkController,
                                focusNode: drinkFocusNode,
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF5F5F5),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey[300]!),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.edit_outlined,
                                  size: 18,
                                  color: Colors.grey[700],
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Customise your meal:',
                                  style: GoogleFonts.poppins(
                                    fontSize:
                                        ScalingUtils.getResponsiveFontSize(12),
                                    fontWeight: FontWeight.w600,
                                    color: Colors.grey[800],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            _buildLoggingTextField(
                              label: 'Meal Title',
                              hint: 'e.g., Chicken Salad, Pasta, etc.',
                              controller: titleController,
                              focusNode: titleFocusNode,
                            ),
                            const SizedBox(height: 12),
                            _buildLoggingTextField(
                              label: 'Meal Description',
                              hint: 'Describe your meal in detail...',
                              controller: descriptionController,
                              focusNode: descriptionFocusNode,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8F9FA),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey[300]!),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.visibility,
                                  size: 18,
                                  color: Colors.grey[700],
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Preview:',
                                  style: GoogleFonts.poppins(
                                    fontSize:
                                        ScalingUtils.getResponsiveFontSize(12),
                                    fontWeight: FontWeight.w600,
                                    color: Colors.grey[800],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _cachedParsedMeal['title']!,
                                  style: GoogleFonts.poppins(
                                    fontSize:
                                        ScalingUtils.getResponsiveFontSize(12),
                                    fontWeight: FontWeight.w600,
                                    color: Colors.black87,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                if (_cachedParsedMeal['description']!
                                    .isNotEmpty) ...[
                                  Text(
                                    _cachedParsedMeal['description']!,
                                    style: GoogleFonts.poppins(
                                      fontSize:
                                          ScalingUtils.getResponsiveFontSize(
                                            12,
                                          ),
                                      fontWeight: FontWeight.w400,
                                      color: Colors.grey[600],
                                      height: 1.4,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                ],
                                if (_cachedParsedMeal['drink']!.isNotEmpty)
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.local_drink_outlined,
                                        size: 16,
                                        color: Colors.blue[600],
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        _cachedParsedMeal['drink']!,
                                        style: GoogleFonts.poppins(
                                          fontSize:
                                              ScalingUtils.getResponsiveFontSize(
                                                12,
                                              ),
                                          fontWeight: FontWeight.w500,
                                          color: Colors.blue[700],
                                          fontStyle: FontStyle.italic,
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      Container(
                        width: double.infinity,
                        height: 50,
                        margin: EdgeInsets.only(
                          bottom: keyboardHeight > 0 ? keyboardHeight + 20 : 20,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                title: Text(
                                  'Share to community',
                                  style: GoogleFonts.poppins(
                                    fontSize:
                                        ScalingUtils.getResponsiveFontSize(12),
                                  ),
                                ),
                                value: _shouldShareToCommunity,
                                onChanged: (value) => setState(
                                  () =>
                                      _shouldShareToCommunity = value ?? false,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 2,
                              child: ElevatedButton(
                                onPressed: _saveLoggedMeal,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFFFF7B39),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: Text(
                                  'Save Meal Log',
                                  style: GoogleFonts.poppins(
                                    fontSize:
                                        ScalingUtils.getResponsiveFontSize(12),
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        height: keyboardHeight > 0 ? keyboardHeight + 80 : 40,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
