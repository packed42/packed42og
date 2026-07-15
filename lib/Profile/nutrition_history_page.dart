import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../scaling_utils.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'dart:io';

class NutritionHistoryPage extends StatefulWidget {
  const NutritionHistoryPage({super.key});

  @override
  State<NutritionHistoryPage> createState() => _NutritionHistoryPageState();
}

class LoggedMeal {
  final String id;
  final String mealType;
  final String? imagePath;
  final String description;
  final DateTime timestamp;
  final int calories;
  final double protein;
  final double carbs;
  final double fats;

  LoggedMeal({
    required this.id,
    required this.mealType,
    this.imagePath,
    required this.description,
    required this.timestamp,
    required this.calories,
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
      'calories': calories,
      'protein': protein,
      'carbs': carbs,
      'fats': fats,
    };
  }

  static LoggedMeal fromMap(Map<String, dynamic> map) {
    return LoggedMeal(
      id: map['id'],
      mealType: map['mealType'],
      imagePath: map['imagePath'],
      description: map['description'],
      timestamp: (map['timestamp'] as Timestamp).toDate(),
      calories: map['calories'],
      protein: map['protein'].toDouble(),
      carbs: map['carbs'].toDouble(),
      fats: map['fats'].toDouble(),
    );
  }
}

class _NutritionHistoryPageState extends State<NutritionHistoryPage> {
  final User? user = FirebaseAuth.instance.currentUser;
  List<LoggedMeal> _allLoggedMeals = [];
  List<LoggedMeal> _filteredMeals = [];
  bool _isLoading = true;
  String _selectedFilter = 'all'; // 'all', 'breakfast', 'lunch', 'dinner'
  DateTimeRange? _selectedDateRange;
  final List<String> _defaultMealImages = [
    'assets/img/box1.png',
    'assets/img/box2.png',
  ];

  @override
  void initState() {
    super.initState();
    _loadNutritionHistory();
  }

  Future<void> _loadNutritionHistory() async {
    if (user == null) {
      setState(() => _isLoading = false);
      return;
    }

    try {
      final mealsSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(user!.uid)
          .collection('loggedMeals')
          .orderBy('timestamp', descending: true)
          .get();

      if (mounted) {
        setState(() {
          _allLoggedMeals = mealsSnapshot.docs
              .map((doc) => LoggedMeal.fromMap(doc.data()))
              .toList();
          _filteredMeals = _allLoggedMeals;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading nutrition history: $e');
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _applyFilters() {
    List<LoggedMeal> filtered = _allLoggedMeals;

    // Apply meal type filter
    if (_selectedFilter != 'all') {
      filtered = filtered
          .where((meal) => meal.mealType.toLowerCase() == _selectedFilter)
          .toList();
    }

    // Apply date range filter
    if (_selectedDateRange != null) {
      filtered = filtered
          .where(
            (meal) =>
                meal.timestamp.isAfter(_selectedDateRange!.start) &&
                meal.timestamp.isBefore(_selectedDateRange!.end),
          )
          .toList();
    }

    setState(() {
      _filteredMeals = filtered;
    });
  }

  void _showFilterDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.6,
        padding: const EdgeInsets.all(20),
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
                  'Filter Meals',
                  style: GoogleFonts.poppins(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Meal Type Filter
            Text(
              'Meal Type',
              style: GoogleFonts.poppins(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildFilterChip('All', 'all'),
                _buildFilterChip('Breakfast', 'breakfast'),
                _buildFilterChip('Lunch', 'lunch'),
                _buildFilterChip('Dinner', 'dinner'),
              ],
            ),
            const SizedBox(height: 24),

            // Date Range Filter
            Text(
              'Date Range',
              style: GoogleFonts.poppins(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () => _selectDateRange(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF5F5F5),
                foregroundColor: Colors.black,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.calendar_today, size: 16),
                  const SizedBox(width: 8),
                  Text(
                    _selectedDateRange == null
                        ? 'Select Date Range'
                        : '${DateFormat('MMM dd, yyyy').format(_selectedDateRange!.start)} - ${DateFormat('MMM dd, yyyy').format(_selectedDateRange!.end)}',
                    style: GoogleFonts.poppins(),
                  ),
                ],
              ),
            ),
            if (_selectedDateRange != null) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: () {
                  setState(() => _selectedDateRange = null);
                  _applyFilters();
                  Navigator.pop(context);
                },
                child: Text(
                  'Clear Date Range',
                  style: GoogleFonts.poppins(color: Colors.red),
                ),
              ),
            ],
            const Spacer(),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: () {
                  _applyFilters();
                  Navigator.pop(context);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFF7B39),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  'Apply Filters',
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip(String label, String value) {
    final isSelected = _selectedFilter == value;
    return FilterChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (selected) {
        setState(() => _selectedFilter = value);
      },
      backgroundColor: Colors.grey[100],
      selectedColor: const Color(0xFFFF7B39).withOpacity(0.2),
      checkmarkColor: const Color(0xFFFF7B39),
      labelStyle: GoogleFonts.poppins(
        color: isSelected ? const Color(0xFFFF7B39) : Colors.black,
        fontWeight: FontWeight.w500,
      ),
    );
  }

  Future<void> _selectDateRange(BuildContext context) async {
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: _selectedDateRange,
    );

    if (picked != null && mounted) {
      setState(() => _selectedDateRange = picked);
    }
  }

  Map<String, String> _parseMealDescription(String description) {
    String title = '';
    String desc = '';
    String drink = '';

    // Check for drink in brackets [ ] - EXACT SAME LOGIC AS NUTRITION.DART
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
      // Handle colon-separated descriptions without drinks
      final colonIndex = description.indexOf(':');
      title = description.substring(0, colonIndex).trim();
      desc = description.substring(colonIndex + 1).trim();
    } else {
      // Simple description without colon or drink
      title = description;
    }

    return {'title': title, 'description': desc, 'drink': drink};
  }

  int _getStableRandomIndex(String mealId, int maxLength) {
    final hash = mealId.hashCode;
    return hash.abs() % maxLength;
  }

  Color _getMealColor(String mealType) {
    switch (mealType) {
      case 'Breakfast':
        return const Color.fromARGB(255, 249, 179, 0);
      case 'Lunch':
        return const Color.fromARGB(255, 140, 112, 85);
      case 'Dinner':
        return const Color.fromARGB(255, 0, 62, 96);
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    ScalingUtils.initializeWithContext(context);

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        surfaceTintColor: const Color(0xFFF5F5F5),
        backgroundColor: const Color(0xFFF5F5F5),
        title: Text(
          'Nutrition History',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            fontSize: ScalingUtils.getResponsiveFontSize(25),
          ),
        ),
        actions: [
          IconButton(
            onPressed: () => _showFilterDialog(context),
            icon: Icon(
              Icons.filter_list,
              size: ScalingUtils.getResponsiveDimension(24),
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _allLoggedMeals.isEmpty
          ? _buildEmptyState()
          : _buildNutritionHistory(),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.restaurant_menu,
            size: ScalingUtils.getResponsiveDimension(80),
            color: Colors.grey[400],
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(16)),
          Text(
            'No Meal History',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(18),
              fontWeight: FontWeight.w600,
              color: Colors.grey[600],
            ),
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(8)),
          Text(
            'Your logged meals will appear here',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(14),
              color: Colors.grey[500],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNutritionHistory() {
    // Group meals by date
    final Map<String, List<LoggedMeal>> groupedMeals = {};

    for (final meal in _filteredMeals) {
      final dateKey = DateFormat('yyyy-MM-dd').format(meal.timestamp);
      if (!groupedMeals.containsKey(dateKey)) {
        groupedMeals[dateKey] = [];
      }
      groupedMeals[dateKey]!.add(meal);
    }

    final sortedDates = groupedMeals.keys.toList()
      ..sort((a, b) => b.compareTo(a));

    return Column(
      children: [
        // Summary Card
        if (_filteredMeals.isNotEmpty) _buildSummaryCard(),

        // Meals List
        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16)),
            itemCount: sortedDates.length,
            itemBuilder: (context, index) {
              final date = sortedDates[index];
              final meals = groupedMeals[date]!;
              final dateTime = DateTime.parse(date);

              return _buildDateSection(dateTime, meals);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryCard() {
    final totalMeals = _filteredMeals.length;
    final breakfastCount = _filteredMeals
        .where((meal) => meal.mealType == 'Breakfast')
        .length;
    final lunchCount = _filteredMeals
        .where((meal) => meal.mealType == 'Lunch')
        .length;
    final dinnerCount = _filteredMeals
        .where((meal) => meal.mealType == 'Dinner')
        .length;

    return Container(
      margin: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16)),
      padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(12),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: ScalingUtils.getResponsiveDimension(8),
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Summary',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(16),
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(12)),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildSummaryItem('Total', '$totalMeals', Icons.restaurant),
              _buildSummaryItem('Breakfast', '$breakfastCount', Icons.wb_sunny),
              _buildSummaryItem('Lunch', '$lunchCount', Icons.cloud),
              _buildSummaryItem('Dinner', '$dinnerCount', Icons.nightlight),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryItem(String label, String value, IconData icon) {
    return Column(
      children: [
        Icon(
          icon,
          size: ScalingUtils.getResponsiveDimension(20),
          color: const Color(0xFFFF7B39),
        ),
        SizedBox(height: ScalingUtils.getResponsiveDimension(4)),
        Text(
          value,
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(16),
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(12),
            color: Colors.grey[600],
          ),
        ),
      ],
    );
  }

  Widget _buildDateSection(DateTime date, List<LoggedMeal> meals) {
    return Container(
      margin: EdgeInsets.only(bottom: ScalingUtils.getResponsiveDimension(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Date Header
          Padding(
            padding: EdgeInsets.only(
              bottom: ScalingUtils.getResponsiveDimension(8),
            ),
            child: Text(
              DateFormat('EEEE, MMMM d, yyyy').format(date),
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(16),
                fontWeight: FontWeight.w600,
                color: Colors.grey[700],
              ),
            ),
          ),

          // Meals for this date
          ...meals.map((meal) => _buildMealCard(meal)),
        ],
      ),
    );
  }

  Widget _buildMealCard(LoggedMeal meal) {
    final mealColor = _getMealColor(meal.mealType);
    final randomIndex = _getStableRandomIndex(
      meal.id,
      _defaultMealImages.length,
    );
    final randomDefaultImage = _defaultMealImages[randomIndex];
    final parsedMeal = _parseMealDescription(meal.description);

    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(bottom: ScalingUtils.getResponsiveDimension(8)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(12),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: ScalingUtils.getResponsiveDimension(4),
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Meal Type Indicator
            Container(
              width: ScalingUtils.getResponsiveDimension(6),
              decoration: BoxDecoration(
                color: mealColor,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(
                    ScalingUtils.getResponsiveDimension(12),
                  ),
                  bottomLeft: Radius.circular(
                    ScalingUtils.getResponsiveDimension(12),
                  ),
                ),
              ),
            ),
            SizedBox(width: ScalingUtils.getResponsiveDimension(12)),

            // Image or Default Asset Image
            if (meal.imagePath != null)
              Expanded(
                flex: 1,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(
                    ScalingUtils.getResponsiveDimension(8),
                  ),
                  child: Image.file(
                    File(meal.imagePath!),
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      return Image.asset(randomDefaultImage, fit: BoxFit.cover);
                    },
                  ),
                ),
              )
            else
              Expanded(
                flex: 1,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(
                    ScalingUtils.getResponsiveDimension(8),
                  ),
                  child: Image.asset(randomDefaultImage, fit: BoxFit.cover),
                ),
              ),

            SizedBox(width: ScalingUtils.getResponsiveDimension(12)),

            // Content
            Expanded(
              flex: 2,
              child: Padding(
                padding: EdgeInsets.all(
                  ScalingUtils.getResponsiveDimension(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Time and Meal Type Row
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Meal Type Badge
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: ScalingUtils.getResponsiveDimension(8),
                            vertical: ScalingUtils.getResponsiveDimension(4),
                          ),
                          decoration: BoxDecoration(
                            color: mealColor.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(
                              ScalingUtils.getResponsiveDimension(6),
                            ),
                            border: Border.all(
                              color: mealColor.withOpacity(0.3),
                            ),
                          ),
                          child: Text(
                            meal.mealType,
                            style: GoogleFonts.poppins(
                              fontSize: ScalingUtils.getResponsiveFontSize(10),
                              color: mealColor,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),

                        // Time
                        Text(
                          DateFormat('HH:mm').format(meal.timestamp),
                          style: GoogleFonts.poppins(
                            fontSize: ScalingUtils.getResponsiveFontSize(12),
                            fontWeight: FontWeight.w500,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),

                    SizedBox(height: ScalingUtils.getResponsiveDimension(8)),

                    // Title - Bold and prominent
                    if (parsedMeal['title']!.isNotEmpty)
                      Text(
                        parsedMeal['title']!,
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(14),
                          fontWeight: FontWeight.w600,
                          color: Colors.black87,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),

                    // Description - Lighter and grey
                    if (parsedMeal['description']!.isNotEmpty) ...[
                      SizedBox(height: ScalingUtils.getResponsiveDimension(4)),
                      Text(
                        parsedMeal['description']!,
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(12),
                          fontWeight: FontWeight.w400,
                          color: Colors.grey[600],
                          height: 1.3,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],

                    // Drink - if present
                    if (parsedMeal['drink']!.isNotEmpty) ...[
                      SizedBox(height: ScalingUtils.getResponsiveDimension(4)),
                      Row(
                        children: [
                          Text(
                            'with ${parsedMeal['drink']!}',
                            style: GoogleFonts.poppins(
                              fontSize: ScalingUtils.getResponsiveFontSize(9),
                              fontWeight: FontWeight.w500,
                              color: Colors.grey[700],
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                          SizedBox(
                            width: ScalingUtils.getResponsiveDimension(4),
                          ),

                          Icon(
                            Icons.local_drink_outlined,
                            size: ScalingUtils.getResponsiveDimension(10),
                            color: const Color.fromARGB(255, 77, 77, 77),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
