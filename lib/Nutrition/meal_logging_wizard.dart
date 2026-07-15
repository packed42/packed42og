import 'package:flutter/material.dart';

import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'dart:io';
import 'dart:async';

class MealLoggingWizard extends StatefulWidget {
  final String mealType;
  final String? imagePath;
  final Map<String, dynamic>? userData; // Add user data parameter

  const MealLoggingWizard({
    super.key,
    required this.mealType,
    this.imagePath,
    this.userData, // Make it optional
  });

  @override
  State<MealLoggingWizard> createState() => _MealLoggingWizardState();
}

class _MealLoggingWizardState extends State<MealLoggingWizard> {
  // Meal suggestion presets
  static const Map<String, List<Map<String, dynamic>>> mealPresets = {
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

  // Drink options
  static const List<Map<String, dynamic>> drinkOptions = [
    {'name': 'No Drink', 'icon': '🚫'},
    {'name': 'Water', 'icon': '💧'},
    {'name': 'Tea/Coffee', 'icon': '☕'},
    {'name': 'Juice', 'icon': '🧃'},
    {'name': 'Soda', 'icon': '🥤'},
    {'name': 'Smoothie', 'icon': '🥤'},
    {'name': 'Other', 'icon': '🥤'},
  ];

  String title = '';
  String description = '';
  String? selectedDrink;
  String? selectedMealType;
  bool showCustomDrinkInput = false;

  // User data variables
  String? _userName;
  String? _userGoal;
  int? _userAge;
  String? _userGender;
  double? _userWeight;
  double? _userHeight;

  late TextEditingController titleController;
  late TextEditingController descriptionController;
  late TextEditingController customDrinkController;

  late FocusNode titleFocusNode;
  late FocusNode descriptionFocusNode;
  late FocusNode drinkFocusNode;
  late ScrollController scrollController;

  final ValueNotifier<String> _cachedDescription = ValueNotifier('');
  final ValueNotifier<Map<String, String>> _cachedParsedMeal = ValueNotifier({
    'title': '',
    'description': '',
    'drink': '',
  });

  Timer? _debounceTimer;
  String? _lastComputedInput;

  @override
  void initState() {
    super.initState();
    _initializeUserData(); // Initialize user data first
    _initializeControllers();
    _setupAutoScroll();
  }

  void _initializeUserData() {
    // Use provided user data or fetch from Firebase
    if (widget.userData != null) {
      _userName = widget.userData!['username'] ?? widget.userData!['name'];
      _userGoal = widget.userData!['goal'];
      _userAge = widget.userData!['age'];
      _userGender = widget.userData!['gender'];
      _userWeight = widget.userData!['weight']?.toDouble();
      _userHeight = widget.userData!['height']?.toDouble();
    } else {
      // Fallback: Try to get user data from Firebase
      _loadUserDataFromFirebase();
    }
  }

  Future<void> _loadUserDataFromFirebase() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();

      if (userDoc.exists) {
        final data = userDoc.data()!;
        setState(() {
          _userName = data['username'] ?? data['name'];
          _userGoal = data['goal'];
          _userAge = data['age'];
          _userGender = data['gender'];
          _userWeight = data['weight']?.toDouble();
          _userHeight = data['height']?.toDouble();
        });
      }
    } catch (e) {
      debugPrint('Error loading user data: $e');
    }
  }

  void _initializeControllers() {
    titleController = TextEditingController();
    descriptionController = TextEditingController();
    customDrinkController = TextEditingController();

    titleFocusNode = FocusNode();
    descriptionFocusNode = FocusNode();
    drinkFocusNode = FocusNode();
    scrollController = ScrollController();

    titleController.addListener(_debouncedUpdate);
    descriptionController.addListener(_debouncedUpdate);
    customDrinkController.addListener(_debouncedUpdate);
  }

  void _debouncedUpdate() {
    if (_debounceTimer?.isActive ?? false) _debounceTimer!.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      _updateCachedValues();
    });
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    titleController.dispose();
    descriptionController.dispose();
    customDrinkController.dispose();
    titleFocusNode.dispose();
    descriptionFocusNode.dispose();
    drinkFocusNode.dispose();
    scrollController.dispose();
    _cachedDescription.dispose();
    _cachedParsedMeal.dispose();
    super.dispose();
  }

  void _updateCachedValues() {
    final newDescription = _buildFinalDescription();
    final newParsedMeal = _parseMealDescription(newDescription);

    if (newDescription != _cachedDescription.value) {
      _cachedDescription.value = newDescription;
      _cachedParsedMeal.value = newParsedMeal;
    }
  }

  void _applyMealPreset(Map<String, dynamic> preset) {
    setState(() {
      titleController.text = preset['name'] as String;
      descriptionController.text = preset['description'] as String;
      selectedMealType = preset['name'] as String;
      title = preset['name'] as String;
      description = preset['description'] as String;
    });
  }

  void _applyDrinkPreset(Map<String, dynamic> drink) {
    setState(() {
      if (drink['name'] == 'Other') {
        showCustomDrinkInput = true;
        selectedDrink = 'Other';
        customDrinkController.clear();
      } else if (drink['name'] == 'No Drink') {
        showCustomDrinkInput = false;
        selectedDrink = null;
        customDrinkController.clear();
      } else {
        showCustomDrinkInput = false;
        selectedDrink = drink['name'] as String;
        customDrinkController.clear();
      }
    });
  }

  void _applyCustomDrink() {
    if (customDrinkController.text.trim().isNotEmpty) {
      setState(() {
        selectedDrink = customDrinkController.text.trim();
      });
    }
  }

  void _clearDrink() {
    setState(() {
      selectedDrink = null;
      showCustomDrinkInput = false;
      customDrinkController.clear();
    });
  }

  String _buildFinalDescription() {
    final currentInput =
        '${titleController.text}|${descriptionController.text}|$selectedDrink|${customDrinkController.text}';
    if (_lastComputedInput == currentInput) {
      return _cachedDescription.value;
    }

    _lastComputedInput = currentInput;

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
            '$mealDescription [${customDrinkController.text.trim()}]';
      } else if (selectedDrink != 'No Drink' && selectedDrink != 'Other') {
        finalDescription = '$mealDescription [$selectedDrink]';
      }
    }

    return finalDescription;
  }

  String _getPresetDescription(String mealType) {
    final preset = mealPresets[widget.mealType]?.firstWhere(
      (p) => p['name'] == mealType,
      orElse: () => {'description': '${widget.mealType} Meal'},
    );
    return (preset!['description'] as String?) ?? '${widget.mealType} Meal';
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

  void _setupAutoScroll() {
    void addFocusListener(FocusNode focusNode) {
      focusNode.addListener(() {
        if (focusNode.hasFocus && mounted) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (focusNode.context != null) {
              Scrollable.ensureVisible(
                focusNode.context!,
                duration: const Duration(milliseconds: 200),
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

  // Enhanced save method with user data
  Future<void> _saveLoggedMeal() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final mealId = DateTime.now().millisecondsSinceEpoch.toString();
      final now = DateTime.now();

      // Calculate estimated nutrition based on user data and meal type
      final estimatedNutrition = _estimateNutrition();

      final loggedMealData = {
        'id': mealId,
        'mealType': widget.mealType,
        'imagePath': widget.imagePath,
        'description': _cachedDescription.value.isNotEmpty
            ? _cachedDescription.value
            : '${widget.mealType} Meal',
        'timestamp': Timestamp.fromDate(now),
        'calories': estimatedNutrition['calories'],
        'protein': estimatedNutrition['protein'],
        'carbs': estimatedNutrition['carbs'],
        'fats': estimatedNutrition['fats'],
        // Add user context
        'userContext': {
          'userId': user.uid,
          'userName': _userName,
          'userGoal': _userGoal,
          'userAge': _userAge,
          'userGender': _userGender,
          'userWeight': _userWeight,
          'userHeight': _userHeight,
        },
      };

      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('loggedMeals')
          .doc(mealId)
          .set(loggedMealData);

      final todayDoc = DateFormat('yyyy-MM-dd').format(DateTime.now());
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('mealTracking')
          .doc(todayDoc)
          .set({
            'mealStatus': {widget.mealType: 'eaten'},
            'lastUpdated': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${widget.mealType} logged successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save meal log: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // Estimate nutrition based on user data and meal type
  Map<String, dynamic> _estimateNutrition() {
    // Base estimates for different meal types
    Map<String, Map<String, dynamic>> baseEstimates = {
      'Breakfast': {
        'calories': 400,
        'protein': 15.0,
        'carbs': 50.0,
        'fats': 15.0,
      },
      'Lunch': {'calories': 600, 'protein': 25.0, 'carbs': 70.0, 'fats': 20.0},
      'Dinner': {'calories': 550, 'protein': 30.0, 'carbs': 45.0, 'fats': 25.0},
    };

    // Get base values for the meal type
    final base =
        baseEstimates[widget.mealType] ??
        {'calories': 500, 'protein': 20.0, 'carbs': 55.0, 'fats': 20.0};

    // Adjust based on user goal
    double goalMultiplier = 1.0;
    if (_userGoal != null) {
      switch (_userGoal?.toLowerCase()) {
        case 'weight loss':
          goalMultiplier = 0.8;
          break;
        case 'muscle gain':
          goalMultiplier = 1.2;
          break;
        case 'maintenance':
          goalMultiplier = 1.0;
          break;
      }
    }

    // Adjust based on user weight (rough estimate)
    double weightMultiplier = 1.0;
    if (_userWeight != null) {
      if (_userWeight! > 80) {
        weightMultiplier = 1.1;
      } else if (_userWeight! < 60) {
        weightMultiplier = 0.9;
      }
    }

    final totalMultiplier = goalMultiplier * weightMultiplier;

    return {
      'calories': (base['calories']! * totalMultiplier).round(),
      'protein': (base['protein']! * totalMultiplier).roundToDouble(),
      'carbs': (base['carbs']! * totalMultiplier).roundToDouble(),
      'fats': (base['fats']! * totalMultiplier).roundToDouble(),
    };
  }

  Widget _buildLoggingTextField({
    required String label,
    required String hint,
    required TextEditingController controller,
    required FocusNode focusNode,
    required Function(String) onChanged,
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
            onChanged: onChanged,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              hintText: hint,
              border: InputBorder.none,
              hintStyle: GoogleFonts.poppins(color: Colors.grey[500]),
              isDense: true,
            ),
            style: GoogleFonts.poppins(),
            maxLines: 2,
            minLines: 1,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final keyboardHeight = MediaQuery.of(context).viewInsets.bottom;
    final screenHeight = MediaQuery.of(context).size.height;
    final maxScrollHeight = screenHeight * 0.92 - keyboardHeight - 80;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      behavior: HitTestBehavior.translucent,
      child: Container(
        height: screenHeight * 0.92,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(20),
            topRight: Radius.circular(20),
          ),
        ),
        child: AnimatedPadding(
          padding: EdgeInsets.only(
            top: 20,
            left: 20,
            right: 20,
            bottom: keyboardHeight > 0 ? keyboardHeight + 10 : 20,
          ),
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Log ${widget.mealType}',
                        style: GoogleFonts.poppins(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (_userName != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          'for $_userName',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: Colors.grey[600],
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                    ],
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
                  fontSize: 14,
                  color: const Color.fromARGB(255, 96, 96, 96),
                  fontStyle: FontStyle.italic,
                  fontWeight: FontWeight.w400,
                ),
              ),
              const SizedBox(height: 8),
              const Divider(height: 1, color: Colors.grey),
              const SizedBox(height: 8),
              Expanded(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: keyboardHeight > 0
                        ? maxScrollHeight
                        : double.infinity,
                  ),
                  child: SingleChildScrollView(
                    controller: scrollController,
                    physics: const ClampingScrollPhysics(),
                    child: Column(
                      children: [
                        if (widget.imagePath != null) _buildImagePreview(),
                        ValueListenableBuilder<Map<String, String>>(
                          valueListenable: _cachedParsedMeal,
                          builder: (context, parsedMeal, child) => Column(
                            children: [
                              _buildMealSuggestions(),
                              _buildDrinkSelection(),
                              _buildManualInput(),
                              _buildPreview(parsedMeal),
                              // Show estimated nutrition if user data is available
                              if (_userGoal != null) _buildNutritionEstimate(),
                            ],
                          ),
                        ),
                        _buildSaveButton(),
                        SizedBox(height: keyboardHeight > 0 ? 60 : 40),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // New widget to show nutrition estimate
  Widget _buildNutritionEstimate() {
    final nutrition = _estimateNutrition();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(top: 16),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F5E8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.green[300]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.insights, size: 18, color: Colors.green[700]),
              const SizedBox(width: 8),
              Text(
                'Estimated Nutrition (based on your profile)',
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.green[800],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildNutritionItem('Calories', '${nutrition['calories']}'),
              _buildNutritionItem('Protein', '${nutrition['protein']}g'),
              _buildNutritionItem('Carbs', '${nutrition['carbs']}g'),
              _buildNutritionItem('Fats', '${nutrition['fats']}g'),
            ],
          ),
          if (_userGoal != null) ...[
            const SizedBox(height: 8),
            Text(
              'Goal: $_userGoal',
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: Colors.green[700],
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildNutritionItem(String label, String value) {
    return Column(
      children: [
        Text(
          value,
          style: GoogleFonts.poppins(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: Colors.green[800],
          ),
        ),
        Text(
          label,
          style: GoogleFonts.poppins(fontSize: 10, color: Colors.green[600]),
        ),
      ],
    );
  }

  // Rest of the existing widget methods remain the same...
  Widget _buildImagePreview() {
    return Container(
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
    );
  }

  Widget _buildMealSuggestions() {
    return Container(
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
          const Row(
            children: [
              Icon(
                Icons.lightbulb_outline,
                size: 18,
                color: Colors.orangeAccent,
              ),
              SizedBox(width: 8),
              Text(
                'Choose a meal type:',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey,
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
                final isSelected = selectedMealType == preset['name'];
                return GestureDetector(
                  onTap: () => _applyMealPreset(preset),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFFFF7B39).withOpacity(0.2)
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
                          preset['icon'] as String,
                          style: const TextStyle(fontSize: 16),
                        ),
                        const SizedBox(width: 6),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              preset['name'] as String,
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: isSelected
                                    ? const Color(0xFFFF7B39)
                                    : Colors.grey[800],
                              ),
                            ),
                            Text(
                              preset['description'] as String,
                              style: GoogleFonts.poppins(
                                fontSize: 10,
                                color: isSelected
                                    ? const Color(0xFFFF7B39).withOpacity(0.8)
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
                        ? const Color(0xFFFF7B39).withOpacity(0.2)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: selectedMealType == null
                          ? const Color(0xFFFF7B39)
                          : Colors.grey[300]!,
                      width: selectedMealType == null ? 2 : 1,
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('➕', style: TextStyle(fontSize: 16)),
                      SizedBox(width: 6),
                      Text(
                        'Other',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey,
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
    );
  }

  Widget _buildDrinkSelection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(top: 16),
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
              const Row(
                children: [
                  Icon(
                    Icons.local_drink_outlined,
                    size: 18,
                    color: Colors.blue,
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Add a drink (optional):',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey,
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
                      fontSize: 12,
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
                final isSelected =
                    selectedDrink == drink['name'] ||
                    (drink['name'] == 'Other' && showCustomDrinkInput);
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
                        color: isSelected ? Colors.blue : Colors.grey[300]!,
                        width: isSelected ? 2 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          drink['icon'] as String,
                          style: const TextStyle(fontSize: 16),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          drink['name'] as String,
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: isSelected ? Colors.blue : Colors.grey[800],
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
              onChanged: (value) => _applyCustomDrink(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildManualInput() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(top: 16),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F5F5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.edit_outlined, size: 18, color: Colors.grey),
              SizedBox(width: 8),
              Text(
                'Customize your meal:',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey,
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
            onChanged: (value) => setState(() => title = value),
          ),
          const SizedBox(height: 12),
          _buildLoggingTextField(
            label: 'Meal Description',
            hint: 'Describe your meal in detail...',
            controller: descriptionController,
            focusNode: descriptionFocusNode,
            onChanged: (value) => setState(() => description = value),
          ),
        ],
      ),
    );
  }

  Widget _buildPreview(Map<String, String> parsedMeal) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(top: 16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FA),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.visibility, size: 18, color: Colors.grey),
              SizedBox(width: 8),
              Text(
                'Preview:',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                parsedMeal['title']!,
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.black87,
                ),
              ),
              if (parsedMeal['description']!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  parsedMeal['description']!,
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    color: Colors.grey[600],
                    height: 1.4,
                  ),
                ),
              ],
              if (parsedMeal['drink']!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      Icons.local_drink_outlined,
                      size: 16,
                      color: Colors.blue[600],
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'with ${parsedMeal['drink']!}',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: Colors.blue[700],
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSaveButton() {
    return Container(
      width: double.infinity,
      height: 50,
      margin: const EdgeInsets.only(top: 24),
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
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}
