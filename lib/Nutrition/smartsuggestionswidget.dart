// SmartSuggestionsWidget.dart
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import '../scaling_utils.dart';
import 'Nutrition.dart';

// Import the LoggedMeal class from Nutrition.dart

// Define Suggestion class
class Suggestion {
  final SuggestionType type;
  final Priority priority;
  final String title;
  final String message;
  final List<String> tips;
  final List<String> evidence;
  final IconData icon;
  final Color color;

  Suggestion({
    required this.type,
    required this.priority,
    required this.title,
    required this.message,
    required this.tips,
    required this.evidence,
    required this.icon,
    required this.color,
  });
}

// Define MealHabit class
class MealHabit {
  final String type;
  final int frequency;
  final List<String> pattern;
  final String severity;
  final String description;

  MealHabit({
    required this.type,
    required this.frequency,
    required this.pattern,
    required this.severity,
    required this.description,
  });
}

// Suggestion Type Enum
enum SuggestionType {
  consistency,
  balance,
  engagement,
  timing,
  frequency,
  breakfast,
  general;

  String get displayName {
    switch (this) {
      case SuggestionType.consistency:
        return 'Consistency';
      case SuggestionType.balance:
        return 'Balance';
      case SuggestionType.engagement:
        return 'Engagement';
      case SuggestionType.timing:
        return 'Timing';
      case SuggestionType.frequency:
        return 'Frequency';
      case SuggestionType.breakfast:
        return 'Breakfast';
      case SuggestionType.general:
        return 'General';
    }
  }
}

// Priority Enum
enum Priority { high, medium, low }

// Time range enum for suggestions
enum TimeRange { pastWeek, thisWeek, pastTwoWeeks }

class SmartSuggestionsWidget extends StatefulWidget {
  final Map<String, List<LoggedMeal>> loggedMeals;
  final Map<String, String> mealStatus;
  final String? refreshKey;

  const SmartSuggestionsWidget({
    super.key,
    required this.loggedMeals,
    required this.mealStatus,
    this.refreshKey,
  });

  @override
  State<SmartSuggestionsWidget> createState() => _SmartSuggestionsWidgetState();
}

class _SmartSuggestionsWidgetState extends State<SmartSuggestionsWidget> {
  final user = FirebaseAuth.instance.currentUser;
  final Map<String, dynamic> _mealHabits = {};
  final Map<String, dynamic> _mealPatterns = {};
  List<Suggestion> _suggestions = [];
  List<MealHabit> _detailedHabits = [];
  bool _isLoading = true;
  List<Map<String, dynamic>> _skippedMealsHistory = [];
  List<Map<String, dynamic>> _notSetBehaviors = [];
  Map<String, List<Map<String, dynamic>>> _notSetByDate = {};

  // Time range for analysis
  TimeRange _selectedTimeRange = TimeRange.pastWeek; // Default to past week
  DateTime _analysisStartDate = DateTime.now().subtract(
    const Duration(days: 7),
  );
  String _timeRangeLabel = 'Past Week';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void didUpdateWidget(SmartSuggestionsWidget oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.refreshKey != oldWidget.refreshKey ||
        !_areMapsEqual(widget.loggedMeals, oldWidget.loggedMeals) ||
        !_areMapsEqual(widget.mealStatus, oldWidget.mealStatus)) {
      _loadData();
    }
  }

  bool _areMapsEqual(Map<String, dynamic> map1, Map<String, dynamic> map2) {
    if (map1.length != map2.length) return false;

    for (var key in map1.keys) {
      if (!map2.containsKey(key)) return false;

      final val1 = map1[key];
      final val2 = map2[key];

      if (val1 is List && val2 is List) {
        if (val1.length != val2.length) return false;
      } else if (val1 != val2) {
        return false;
      }
    }

    return true;
  }

  // Update time range selection
  void _updateTimeRange(TimeRange timeRange) {
    setState(() {
      _selectedTimeRange = timeRange;
      final now = DateTime.now();

      switch (timeRange) {
        case TimeRange.pastWeek:
          _analysisStartDate = now.subtract(const Duration(days: 7));
          _timeRangeLabel = 'Past Week';
          break;
        case TimeRange.thisWeek:
          // Start of this week (Monday)
          final today = DateTime.now();
          _analysisStartDate = today.subtract(
            Duration(days: today.weekday - 1),
          );
          _timeRangeLabel = 'This Week';
          break;
        case TimeRange.pastTwoWeeks:
          _analysisStartDate = now.subtract(const Duration(days: 14));
          _timeRangeLabel = 'Past 2 Weeks';
          break;
      }

      _loadData();
    });
  }

  Future<void> _loadData() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
      });
    }

    await _loadMealHistoryAndBehaviors();
    _analyzeCurrentDay();

    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _loadMealHistoryAndBehaviors() async {
    if (user == null) return;

    try {
      // Load meal behaviors based on selected time range
      final behaviorsSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(user!.uid)
          .collection('mealBehaviors')
          .where(
            'timestamp',
            isGreaterThan: Timestamp.fromDate(_analysisStartDate),
          )
          .orderBy('timestamp', descending: true)
          .get();

      // Load logged meals for analysis
      final mealsSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(user!.uid)
          .collection('loggedMeals')
          .where(
            'timestamp',
            isGreaterThan: Timestamp.fromDate(_analysisStartDate),
          )
          .get();

      // Analyze behaviors - PASS BOTH BEHAVIORS AND MEALS
      _analyzeBehaviors(behaviorsSnapshot.docs, mealsSnapshot.docs);

      // Analyze meal patterns
      _analyzeMealPatterns(mealsSnapshot.docs);

      // Generate detailed habits
      _generateDetailedHabits();

      // Generate suggestions
      _generateIntelligentSuggestions();
    } catch (e) {
      debugPrint('Error loading meal data: $e');
      _analyzeBasicPatterns();
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // Updated _analyzeBehaviors method:
  void _analyzeBehaviors(
    List<QueryDocumentSnapshot> behaviors,
    List<QueryDocumentSnapshot> meals,
  ) {
    Map<String, List<Map<String, dynamic>>> behaviorsByMeal = {
      'Breakfast': [],
      'Lunch': [],
      'Dinner': [],
    };

    List<Map<String, dynamic>> skippedMeals = [];
    List<Map<String, dynamic>> notSetBehaviors = [];
    _notSetByDate = {};

    // Create a map of logged meals by date and meal type for quick lookup
    Map<String, Map<String, bool>> loggedMealsByDate = {};
    for (var doc in meals) {
      final data = doc.data() as Map<String, dynamic>;
      final mealType = data['mealType']?.toString() ?? 'Unknown';
      final timestamp =
          (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now();
      final date =
          data['date']?.toString() ??
          DateFormat('yyyy-MM-dd').format(timestamp);

      if (!loggedMealsByDate.containsKey(date)) {
        loggedMealsByDate[date] = {};
      }
      loggedMealsByDate[date]![mealType] = true;
    }

    for (var doc in behaviors) {
      final data = doc.data() as Map<String, dynamic>;
      final meal = data['meal']?.toString() ?? 'Unknown';
      final behavior = data['behavior']?.toString() ?? 'unknown';
      final timestamp =
          (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now();
      final date =
          data['date']?.toString() ??
          DateFormat('yyyy-MM-dd').format(timestamp);
      final formattedDate = DateFormat('MMM d, yyyy').format(timestamp);
      final day = DateFormat('EEEE').format(timestamp);

      final behaviorRecord = {
        'meal': meal,
        'behavior': behavior,
        'date': date,
        'formattedDate': formattedDate,
        'day': day,
        'timestamp': timestamp,
        'hour': data['hour'] ?? timestamp.hour,
        'mealTimeRange': data['mealTimeRange'] ?? '',
      };

      if (behaviorsByMeal.containsKey(meal)) {
        behaviorsByMeal[meal]!.add(behaviorRecord);
      }

      // Track skipped meals for history (user actively skipped)
      if (behavior == 'skipped') {
        // Check if this meal was actually logged (it shouldn't be)
        final wasLogged = loggedMealsByDate[date]?[meal] ?? false;
        if (!wasLogged) {
          skippedMeals.add({
            'meal': meal,
            'date': date,
            'formattedDate': formattedDate,
            'day': day,
            'timestamp': timestamp,
            'isSkipped': true,
          });
        }
      }

      // Track not_set behaviors (no user interaction yet)
      // ONLY if the meal wasn't actually logged
      if (behavior == 'not_set') {
        final wasLogged = loggedMealsByDate[date]?[meal] ?? false;

        if (!wasLogged) {
          notSetBehaviors.add({
            'meal': meal,
            'date': date,
            'formattedDate': formattedDate,
            'day': day,
            'timestamp': timestamp,
            'isNotSet': true,
          });

          // Group by date for better display
          if (!_notSetByDate.containsKey(date)) {
            _notSetByDate[date] = [];
          }
          _notSetByDate[date]!.add({
            'meal': meal,
            'date': date,
            'formattedDate': formattedDate,
            'day': day,
            'timestamp': timestamp,
          });
        }
      }
    }

    _mealHabits['behaviors'] = behaviorsByMeal;
    _skippedMealsHistory = skippedMeals;
    _notSetBehaviors = notSetBehaviors;
  }

  void _analyzeMealPatterns(List<QueryDocumentSnapshot> meals) {
    Map<String, List<Map<String, dynamic>>> mealsByType = {
      'Breakfast': [],
      'Lunch': [],
      'Dinner': [],
    };

    Map<String, List<int>> timePatterns = {
      'Breakfast': [],
      'Lunch': [],
      'Dinner': [],
    };

    // Analyze each meal
    for (var doc in meals) {
      final data = doc.data() as Map<String, dynamic>;
      final mealType = data['mealType']?.toString() ?? 'Unknown';
      final timestamp =
          (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now();
      final hour = timestamp.hour;
      final description = data['description']?.toString() ?? '';

      final mealRecord = {
        'timestamp': timestamp,
        'hour': hour,
        'description': description,
        'date': DateFormat('yyyy-MM-dd').format(timestamp),
      };

      if (mealsByType.containsKey(mealType)) {
        mealsByType[mealType]!.add(mealRecord);
        timePatterns[mealType]!.add(hour);
      }
    }

    // Calculate statistics
    Map<String, dynamic> statistics = {};
    for (var mealType in mealsByType.keys) {
      final times = timePatterns[mealType] ?? [];

      if (mealsByType[mealType]!.isNotEmpty) {
        statistics[mealType] = {
          'totalMeals': mealsByType[mealType]!.length,
          'avgTime': times.isNotEmpty
              ? times.reduce((a, b) => a + b) / times.length
              : null,
          'consistency': _calculateTimeConsistency(times),
          'daysWithMeals': _countDaysWithMeals(mealsByType[mealType]!),
        };
      }
    }

    _mealHabits['patterns'] = statistics;
    _mealHabits['mealsByType'] = mealsByType;
  }

  int _countDaysWithMeals(List<Map<String, dynamic>> meals) {
    final uniqueDays = <String>{};
    for (var meal in meals) {
      final date = meal['date']?.toString() ?? '';
      if (date.isNotEmpty) {
        uniqueDays.add(date);
      }
    }
    return uniqueDays.length;
  }

  double _calculateTimeConsistency(List<int> times) {
    if (times.length < 2) return 0.0;

    int consistentCount = 0;
    for (int i = 1; i < times.length; i++) {
      if ((times[i] - times[i - 1]).abs() <= 1) {
        consistentCount++;
      }
    }

    return consistentCount / (times.length - 1);
  }

  // Updated _generateDetailedHabits method:
  void _generateDetailedHabits() {
    List<MealHabit> habits = [];
    final patterns = _mealHabits['patterns'] ?? {};

    // 1. Analyze meal patterns (logged meals) - SHOW ALL LOGGED PATTERNS
    for (var mealType in patterns.keys) {
      final stats = patterns[mealType] as Map<String, dynamic>?;
      if (stats != null && (stats['totalMeals'] as int?) != null) {
        final daysWithMeals = stats['daysWithMeals'] as int? ?? 0;
        final totalDays = _getTotalDaysInRange();
        final totalMeals = stats['totalMeals'] as int? ?? 0;

        if (totalMeals > 0) {
          final mealFrequency = daysWithMeals / totalDays;

          String frequencyDescription;
          if (mealFrequency >= 0.8) {
            frequencyDescription = 'consistently';
          } else if (mealFrequency >= 0.5) {
            frequencyDescription = 'often';
          } else {
            frequencyDescription = 'occasionally';
          }

          habits.add(
            MealHabit(
              type: '$mealType Logging',
              frequency: totalMeals,
              pattern: ['$totalMeals meals over $daysWithMeals days'],
              severity: mealFrequency >= 0.7 ? 'Good' : 'Monitor',
              description:
                  'You logged $mealType $frequencyDescription ($daysWithMeals out of $totalDays days)',
            ),
          );
        } else {
          // Track if meal type was never logged
          habits.add(
            MealHabit(
              type: '$mealType Logging',
              frequency: 0,
              pattern: ['No $mealType logged'],
              severity: 'High',
              description:
                  'You haven\'t logged any $mealType meals in the $_timeRangeLabel',
            ),
          );
        }
      }
    }

    // 2. Analyze meal timing consistency
    for (var mealType in patterns.keys) {
      final stats = patterns[mealType] as Map<String, dynamic>?;
      if (stats != null &&
          (stats['consistency'] as double?) != null &&
          stats['consistency'] < 0.6 &&
          (stats['totalMeals'] as int?) != null &&
          stats['totalMeals'] > 3) {
        habits.add(
          MealHabit(
            type: 'Irregular $mealType Time',
            frequency: stats['totalMeals'],
            pattern: ['Timing varies significantly'],
            severity: 'Moderate',
            description:
                'Your ${mealType.toLowerCase()} times are inconsistent',
          ),
        );
      }
    }

    // 3. Track ALL meal recording status (logged, unrecorded, skipped)
    // Get total days in range
    final totalDays = _getTotalDaysInRange();

    // Initialize tracking
    Map<String, Map<String, int>> mealTracking = {
      'Breakfast': {'logged': 0, 'skipped': 0, 'unrecorded': 0},
      'Lunch': {'logged': 0, 'skipped': 0, 'unrecorded': 0},
      'Dinner': {'logged': 0, 'skipped': 0, 'unrecorded': 0},
    };

    // Count logged meals from patterns
    for (var mealType in patterns.keys) {
      final stats = patterns[mealType] as Map<String, dynamic>?;
      if (stats != null) {
        final totalMeals = stats['totalMeals'] as int? ?? 0;
        mealTracking[mealType]!['logged'] = totalMeals;
      }
    }

    // Count skipped meals
    for (var skipped in _skippedMealsHistory) {
      final meal = skipped['meal']?.toString() ?? 'Unknown';
      if (mealTracking.containsKey(meal)) {
        mealTracking[meal]!['skipped'] =
            (mealTracking[meal]!['skipped'] ?? 0) + 1;
      }
    }

    // Count unrecorded meals (NOT_SET behaviors that weren't logged)
    for (var notSet in _notSetBehaviors) {
      final meal = notSet['meal']?.toString() ?? 'Unknown';
      if (mealTracking.containsKey(meal)) {
        mealTracking[meal]!['unrecorded'] =
            (mealTracking[meal]!['unrecorded'] ?? 0) + 1;
      }
    }

    // Add comprehensive meal tracking habits
    for (var mealType in mealTracking.keys) {
      final logged = mealTracking[mealType]!['logged'] ?? 0;
      final skipped = mealTracking[mealType]!['skipped'] ?? 0;
      final unrecorded = mealTracking[mealType]!['unrecorded'] ?? 0;
      final totalPossible = totalDays; // 1 meal per day
      final recorded = logged + skipped; // Both logged and skipped are recorded
      final totalOccurrences = recorded + unrecorded;

      // Only add habit if there's data
      if (totalOccurrences > 0) {
        // Calculate percentages
        final loggedPercent = (logged / totalPossible * 100).toInt();
        final skippedPercent = (skipped / totalPossible * 100).toInt();
        final unrecordedPercent = (unrecorded / totalPossible * 100).toInt();

        List<String> patterns = [];
        if (logged > 0) patterns.add('$logged logged ($loggedPercent%)');
        if (skipped > 0) patterns.add('$skipped skipped ($skippedPercent%)');
        if (unrecorded > 0) {
          patterns.add('$unrecorded unrecorded ($unrecordedPercent%)');
        }

        habits.add(
          MealHabit(
            type: '$mealType Tracking',
            frequency: totalOccurrences,
            pattern: patterns,
            severity: _getTrackingSeverity(
              logged,
              skipped,
              unrecorded,
              totalPossible,
            ),
            description: _getTrackingDescription(
              mealType,
              logged,
              skipped,
              unrecorded,
              totalPossible,
            ),
          ),
        );
      }
    }

    // 4. Add overall summary for the time range
    final totalLogged =
        (patterns['Breakfast']?['totalMeals'] ?? 0) +
        (patterns['Lunch']?['totalMeals'] ?? 0) +
        (patterns['Dinner']?['totalMeals'] ?? 0);
    final totalSkipped = _skippedMealsHistory.length;
    final totalUnrecorded = _notSetBehaviors.length;
    final totalRecorded = totalLogged + totalSkipped;
    final totalPossibleMeals = totalDays * 3; // 3 meals per day

    habits.add(
      MealHabit(
        type: '$_timeRangeLabel Summary',
        frequency: totalRecorded + totalUnrecorded,
        pattern: [
          '$totalLogged meals logged',
          '$totalSkipped meals skipped',
          '$totalUnrecorded meals unrecorded',
        ],
        severity: _getOverallSeverity(totalRecorded, totalPossibleMeals),
        description:
            'You recorded $totalRecorded out of $totalPossibleMeals possible meals '
            '(${(totalRecorded / totalPossibleMeals * 100).toInt()}% recorded)',
      ),
    );

    _detailedHabits = habits;
  }

  // Helper methods for severity and description
  String _getTrackingSeverity(
    int logged,
    int skipped,
    int unrecorded,
    int totalDays,
  ) {
    final totalRecorded = logged + skipped;
    final totalPossible = totalDays; // 1 meal per day
    final recordedPercentage = (totalRecorded / totalPossible) * 100;

    if (recordedPercentage >= 80) return 'Excellent';
    if (recordedPercentage >= 60) return 'Good';
    if (recordedPercentage >= 40) return 'Moderate';
    if (recordedPercentage >= 20) return 'Low';
    return 'Very Low';
  }

  String _getTrackingDescription(
    String mealType,
    int logged,
    int skipped,
    int unrecorded,
    int totalDays,
  ) {
    final totalRecorded = logged + skipped;
    final recordedPercentage = (totalRecorded / totalDays * 100).toInt();

    List<String> parts = [];
    if (logged > 0) parts.add('$logged logged');
    if (skipped > 0) parts.add('$skipped skipped');

    String description =
        'You recorded $totalRecorded $mealType meals ($recordedPercentage% of days)';
    if (parts.isNotEmpty) {
      description += ' (${parts.join(', ')})';
    }
    if (unrecorded > 0) {
      description += ', with $unrecorded unrecorded';
    }

    return description;
  }

  String _getOverallSeverity(int totalRecorded, int totalPossibleMeals) {
    final recordedPercentage = (totalRecorded / totalPossibleMeals) * 100;

    if (recordedPercentage >= 80) return 'Excellent';
    if (recordedPercentage >= 60) return 'Good';
    if (recordedPercentage >= 40) return 'Moderate';
    if (recordedPercentage >= 20) return 'Low';
    return 'Very Low';
  }

  // Updated _getSortedHabits method:
  List<MealHabit> _getSortedHabits() {
    // Sort habits: overall summary first, then tracking, then patterns, then skipped
    List<MealHabit> sortedHabits = [];

    // 1. Add overall summary first
    sortedHabits.addAll(
      _detailedHabits.where((h) => h.type.contains('Summary')),
    );

    // 2. Add meal tracking habits
    sortedHabits.addAll(
      _detailedHabits.where((h) => h.type.contains('Tracking')),
    );

    // 3. Add logging habits
    sortedHabits.addAll(
      _detailedHabits.where((h) => h.type.contains('Logging')),
    );

    // 4. Add other habits (timing, etc.)
    sortedHabits.addAll(
      _detailedHabits.where(
        (h) =>
            !h.type.contains('Summary') &&
            !h.type.contains('Tracking') &&
            !h.type.contains('Logging'),
      ),
    );

    return sortedHabits;
  }

  int _getTotalDaysInRange() {
    switch (_selectedTimeRange) {
      case TimeRange.pastWeek:
        return 7;
      case TimeRange.thisWeek:
        final today = DateTime.now();
        return today.weekday; // Days from Monday to today
      case TimeRange.pastTwoWeeks:
        return 14;
    }
  }

  void _generateIntelligentSuggestions() {
    List<Suggestion> suggestions = [];

    // Add time range context to suggestions
    final timeContext = _timeRangeLabel.toLowerCase();

    // 1. "Not set" behaviors (no interaction) - Show detailed information FIRST
    if (_notSetBehaviors.isNotEmpty) {
      final totalNotSetCount = _notSetBehaviors.length;
      final daysWithNotSet = _notSetByDate.length;

      // Group by date for better evidence display
      List<String> notSetEvidence = [];
      final sortedDates = _notSetByDate.keys.toList()
        ..sort((a, b) => b.compareTo(a)); // Sort dates descending

      for (var date in sortedDates.take(3)) {
        final dayNotSet = _notSetByDate[date]!;
        final formattedDate = DateFormat('MMM d').format(DateTime.parse(date));
        final meals = dayNotSet.map((record) => record['meal']).join(', ');
        notSetEvidence.add("$formattedDate: $meals");
      }

      if (sortedDates.length > 3) {
        notSetEvidence.add("... and ${sortedDates.length - 3} more days");
      }

      suggestions.add(
        Suggestion(
          type: SuggestionType.engagement,
          priority: _getNotSetPriority(totalNotSetCount),
          title: "Unrecorded Meal Times",
          message:
              "You haven't recorded $totalNotSetCount meal${totalNotSetCount > 1 ? 's' : ''} across $daysWithNotSet day${daysWithNotSet > 1 ? 's' : ''} in the $timeContext",
          tips: [
            "Check the app during meal times to log your status",
            "Set reminders to record if you ate or skipped",
            "Use the quick 'ate' or 'skipped' buttons for faster logging",
          ],
          evidence: notSetEvidence,
          icon: Icons.edit_note,
          color: Colors.blueGrey,
        ),
      );
    }

    // 2. Skipped meals suggestions (user actively skipped)
    if (_skippedMealsHistory.isNotEmpty) {
      suggestions.add(
        Suggestion(
          type: SuggestionType.consistency,
          priority: _getSkippedPriority(_skippedMealsHistory.length),
          title: "Skipped Meals Pattern",
          message:
              "You've actively skipped ${_skippedMealsHistory.length} meals in the $timeContext",
          tips: [
            "Set recurring meal reminders",
            "Prepare quick meal options for busy days",
            "Keep healthy snacks available for when you miss meals",
          ],
          evidence: _skippedMealsHistory
              .take(3)
              .map((s) => "${s['formattedDate']}: Skipped ${s['meal']}")
              .toList(),
          icon: Icons.no_meals,
          color: Colors.red,
        ),
      );
    }

    // 3. Check for consistent patterns
    final patterns = _mealHabits['patterns'] as Map<String, dynamic>? ?? {};

    for (var mealType in patterns.keys) {
      final stats = patterns[mealType] as Map<String, dynamic>?;
      if (stats != null) {
        final daysWithMeals = stats['daysWithMeals'] as int? ?? 0;
        final totalDays = _getTotalDaysInRange();
        final consistencyRate = daysWithMeals / totalDays;

        if (consistencyRate >= 0.8) {
          // Positive reinforcement for consistent meals
          suggestions.add(
            Suggestion(
              type: SuggestionType.consistency,
              priority: Priority.low,
              title: "Great $mealType Consistency!",
              message:
                  "You've logged $mealType on $daysWithMeals out of $totalDays days in the $timeContext",
              tips: [
                "Keep up the consistent routine",
                "Try adding variety to your $mealType meals",
                "Consider meal prepping for even more consistency",
              ],
              evidence: [
                "$daysWithMeals/$totalDays days with $mealType logged",
              ],
              icon: Icons.check_circle,
              color: Colors.green,
            ),
          );
        } else if (consistencyRate < 0.3 && daysWithMeals > 0) {
          // Suggestion for inconsistent meals
          suggestions.add(
            Suggestion(
              type: SuggestionType.consistency,
              priority: Priority.medium,
              title: "Improve $mealType Logging Consistency",
              message:
                  "You've only logged $mealType on $daysWithMeals out of $totalDays days in the $timeContext",
              tips: [
                "Set a specific time to log $mealType each day",
                "Prepare $mealType options in advance",
                "Use reminders to build the logging habit",
              ],
              evidence: [
                "$daysWithMeals/$totalDays days with $mealType logged",
              ],
              icon: Icons.schedule,
              color: Colors.orange,
            ),
          );
        }
      }
    }

    // 4. Positive reinforcement for good habits (if no other suggestions)
    if (suggestions.isEmpty) {
      suggestions.add(
        Suggestion(
          type: SuggestionType.general,
          priority: Priority.low,
          title: "Good Start with Meal Tracking",
          message:
              "You're building meal tracking habits. Continue logging to get more personalized suggestions.",
          tips: [
            "Try to log at least one meal each day",
            "Set consistent meal times",
            "Use the photo feature to make logging easier",
          ],
          evidence: ["Starting meal tracking journey"],
          icon: Icons.emoji_events,
          color: Colors.green,
        ),
      );
    }

    // Sort by priority (high first, then medium, then low)
    suggestions.sort((a, b) => b.priority.index.compareTo(a.priority.index));

    // Limit to 3 main suggestions
    if (suggestions.length > 3) {
      suggestions = suggestions.sublist(0, 3);
    }

    setState(() {
      _suggestions = suggestions;
    });
  }

  Priority _getSkippedPriority(int skippedCount) {
    final totalDays = _getTotalDaysInRange();
    final skipRate = skippedCount / (totalDays * 3); // 3 meals per day

    if (skipRate > 0.3) return Priority.high;
    if (skipRate > 0.15) return Priority.medium;
    return Priority.low;
  }

  Priority _getNotSetPriority(int notSetCount) {
    final totalDays = _getTotalDaysInRange();
    final notSetRate = notSetCount / (totalDays * 3); // 3 meals per day

    if (notSetRate > 0.5) return Priority.high;
    if (notSetRate > 0.25) return Priority.medium;
    return Priority.low;
  }

  void _analyzeBasicPatterns() {
    final patterns = {
      'Breakfast': {'totalMeals': widget.loggedMeals['Breakfast']?.length ?? 0},
      'Lunch': {'totalMeals': widget.loggedMeals['Lunch']?.length ?? 0},
      'Dinner': {'totalMeals': widget.loggedMeals['Dinner']?.length ?? 0},
    };

    _mealHabits['patterns'] = patterns;
    _generateBasicSuggestions();
  }

  void _generateBasicSuggestions() {
    List<Suggestion> suggestions = [];

    // Check for not_set status (not recorded yet) - ONLY if not logged
    final notSetMeals = _getActualNotSetMealsDetails();
    if (notSetMeals.isNotEmpty) {
      final notSetCount = notSetMeals.length;
      final mealsList = notSetMeals.map((m) => m['meal']).join(', ');

      suggestions.add(
        Suggestion(
          type: SuggestionType.engagement,
          priority: notSetCount >= 2 ? Priority.medium : Priority.low,
          title: "Record Your Meal Status",
          message:
              "You have $notSetCount meal${notSetCount > 1 ? 's' : ''} today that haven't been recorded yet ($mealsList).",
          tips: [
            "Update whether you ate or skipped these meals",
            "Use the quick action buttons",
            "Set a reminder to check meal status",
          ],
          evidence: notSetMeals
              .map((m) => "${m['meal']}: Not recorded")
              .toList(),
          icon: Icons.edit_note,
          color: Colors.blueGrey,
        ),
      );
    }

    if (_getTotalMealsCount() == 0) {
      suggestions.add(
        Suggestion(
          type: SuggestionType.consistency,
          priority: Priority.medium,
          title: "Start Tracking Your Meals",
          message:
              "You haven't logged any meals today. Tracking helps build awareness.",
          tips: [
            "Log your next meal when you eat",
            "Set a reminder for meal times",
            "Start with just one meal per day",
          ],
          evidence: ["No meals logged today"],
          icon: Icons.restaurant,
          color: Colors.blue,
        ),
      );
    }

    final skippedCount = _getActualSkippedMealsCount();
    if (skippedCount > 0) {
      suggestions.add(
        Suggestion(
          type: SuggestionType.consistency,
          priority: skippedCount >= 2 ? Priority.high : Priority.medium,
          title: "Skipped Meals Today",
          message:
              "You've actively skipped $skippedCount meal${skippedCount > 1 ? 's' : ''} today.",
          tips: [
            "Try to eat at regular intervals",
            "Keep healthy snacks available",
            "Set reminders for meal times",
          ],
          evidence: [
            "$skippedCount meal${skippedCount > 1 ? 's' : ''} actively skipped today",
          ],
          icon: Icons.no_meals,
          color: Colors.orange,
        ),
      );
    }

    setState(() {
      _suggestions = suggestions.isNotEmpty
          ? suggestions
          : [_createDefaultSuggestion()];
    });
  }

  List<Map<String, dynamic>> _getActualNotSetMealsDetails() {
    List<Map<String, dynamic>> notSetMeals = [];

    // Check each meal type - only if not logged
    if (widget.mealStatus['Breakfast'] == 'not_set' &&
        (widget.loggedMeals['Breakfast']?.length ?? 0) == 0) {
      notSetMeals.add({'meal': 'Breakfast', 'time': 'Morning'});
    }
    if (widget.mealStatus['Lunch'] == 'not_set' &&
        (widget.loggedMeals['Lunch']?.length ?? 0) == 0) {
      notSetMeals.add({'meal': 'Lunch', 'time': 'Afternoon'});
    }
    if (widget.mealStatus['Dinner'] == 'not_set' &&
        (widget.loggedMeals['Dinner']?.length ?? 0) == 0) {
      notSetMeals.add({'meal': 'Dinner', 'time': 'Evening'});
    }

    return notSetMeals;
  }

  int _getActualSkippedMealsCount() {
    int skipped = 0;
    // Only count as skipped if not logged
    if (widget.mealStatus['Breakfast'] == 'skipped' &&
        (widget.loggedMeals['Breakfast']?.length ?? 0) == 0) {
      skipped++;
    }
    if (widget.mealStatus['Lunch'] == 'skipped' &&
        (widget.loggedMeals['Lunch']?.length ?? 0) == 0) {
      skipped++;
    }
    if (widget.mealStatus['Dinner'] == 'skipped' &&
        (widget.loggedMeals['Dinner']?.length ?? 0) == 0) {
      skipped++;
    }
    return skipped;
  }

  Suggestion _createDefaultSuggestion() {
    return Suggestion(
      type: SuggestionType.general,
      priority: Priority.low,
      title: "Healthy Eating Journey",
      message: "Start tracking your meals to get personalized suggestions.",
      tips: [
        "Log at least one meal today",
        "Try to eat at consistent times",
        "Include protein in each meal",
      ],
      evidence: ["New to meal tracking"],
      icon: Icons.health_and_safety,
      color: Colors.teal,
    );
  }

  void _analyzeCurrentDay() {
    final Map<String, dynamic> todayAnalysis = {
      'breakfast': {
        'count': widget.loggedMeals['Breakfast']?.length ?? 0,
        'status': widget.mealStatus['Breakfast'] ?? 'not_set',
        'time': _getAverageMealTime('Breakfast'),
        'isSkipped':
            widget.mealStatus['Breakfast'] == 'skipped' &&
            (widget.loggedMeals['Breakfast']?.length ?? 0) == 0,
        'isNotSet':
            widget.mealStatus['Breakfast'] == 'not_set' &&
            (widget.loggedMeals['Breakfast']?.length ?? 0) == 0,
        'isLogged': (widget.loggedMeals['Breakfast']?.length ?? 0) > 0,
      },
      'lunch': {
        'count': widget.loggedMeals['Lunch']?.length ?? 0,
        'status': widget.mealStatus['Lunch'] ?? 'not_set',
        'time': _getAverageMealTime('Lunch'),
        'isSkipped':
            widget.mealStatus['Lunch'] == 'skipped' &&
            (widget.loggedMeals['Lunch']?.length ?? 0) == 0,
        'isNotSet':
            widget.mealStatus['Lunch'] == 'not_set' &&
            (widget.loggedMeals['Lunch']?.length ?? 0) == 0,
        'isLogged': (widget.loggedMeals['Lunch']?.length ?? 0) > 0,
      },
      'dinner': {
        'count': widget.loggedMeals['Dinner']?.length ?? 0,
        'status': widget.mealStatus['Dinner'] ?? 'not_set',
        'time': _getAverageMealTime('Dinner'),
        'isSkipped':
            widget.mealStatus['Dinner'] == 'skipped' &&
            (widget.loggedMeals['Dinner']?.length ?? 0) == 0,
        'isNotSet':
            widget.mealStatus['Dinner'] == 'not_set' &&
            (widget.loggedMeals['Dinner']?.length ?? 0) == 0,
        'isLogged': (widget.loggedMeals['Dinner']?.length ?? 0) > 0,
      },
      'totalMeals': _getTotalMealsCount(),
      'skippedMeals': _getActualSkippedMealsCount(),
      'notSetMeals': _getActualNotSetMealsDetails().length,
      'notSetDetails': _getActualNotSetMealsDetails(),
      'lateNightMeals': _countLateNightMeals(),
      'mealFrequency': _analyzeMealFrequency(),
    };

    _mealPatterns['today'] = todayAnalysis;
  }

  int _getTotalMealsCount() {
    return (widget.loggedMeals['Breakfast']?.length ?? 0) +
        (widget.loggedMeals['Lunch']?.length ?? 0) +
        (widget.loggedMeals['Dinner']?.length ?? 0);
  }

  DateTime? _getAverageMealTime(String mealType) {
    final meals = widget.loggedMeals[mealType] ?? [];
    if (meals.isEmpty) return null;

    final totalSeconds = meals.fold(0, (sum, meal) {
      final timeOfDay = meal.timestamp.hour * 3600 + meal.timestamp.minute * 60;
      return sum + timeOfDay;
    });

    final averageSeconds = totalSeconds ~/ meals.length;
    final now = DateTime.now();
    return DateTime(
      now.year,
      now.month,
      now.day,
      averageSeconds ~/ 3600,
      (averageSeconds % 3600) ~/ 60,
    );
  }

  int _countLateNightMeals() {
    int count = 0;
    for (var mealType in ['Breakfast', 'Lunch', 'Dinner']) {
      final meals = widget.loggedMeals[mealType] ?? [];
      for (var meal in meals) {
        if (meal.timestamp.hour >= 21) {
          count++;
        }
      }
    }
    return count;
  }

  String _analyzeMealFrequency() {
    final breakfastCount = widget.loggedMeals['Breakfast']?.length ?? 0;
    final lunchCount = widget.loggedMeals['Lunch']?.length ?? 0;
    final dinnerCount = widget.loggedMeals['Dinner']?.length ?? 0;

    if (breakfastCount == 0 && lunchCount == 0 && dinnerCount == 0) {
      return 'none';
    }
    if (breakfastCount == 1 && lunchCount == 1 && dinnerCount == 1) {
      return 'balanced';
    }
    if (breakfastCount == 0 && lunchCount >= 1 && dinnerCount >= 1) {
      return 'skipped_breakfast';
    }
    if (dinnerCount >= 2) return 'multiple_dinner';
    return 'irregular';
  }

  @override
  Widget build(BuildContext context) {
    ScalingUtils.initializeWithContext(context);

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
          colors: [Color(0xFFF0F8FF), Color(0xFFE6F2FF), Color(0xFFF0F8FF)],
          stops: [0.0, 0.5, 1.0],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.blue.withOpacity(0.1),
            spreadRadius: 3,
            blurRadius: 10,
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
                Icons.insights,
                size:
                    ScalingUtils.screenWidth *
                    ScalingUtils.scaledMealIconSizeFactor *
                    0.6,
                color: const Color.fromARGB(255, 74, 144, 226),
              ),
              SizedBox(
                width:
                    ScalingUtils.screenWidth *
                    ScalingUtils.scaledSidePaddingFactor *
                    0.4,
              ),
              Text(
                'Smart Suggestions',
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(17),
                  fontWeight: FontWeight.w600,
                  color: Colors.blue[800],
                ),
              ),
              const Spacer(),
              // Time range selector - FIXED VERSION
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: ScalingUtils.screenWidth * 0.02,
                  vertical: ScalingUtils.screenHeight * 0.002,
                ),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(
                    ScalingUtils.screenWidth * 0.02,
                  ),
                  border: Border.all(color: Colors.blue.withOpacity(0.3)),
                ),
                child: DropdownButton<TimeRange>(
                  value: _selectedTimeRange,
                  underline: const SizedBox(),
                  icon: Icon(
                    Icons.arrow_drop_down,
                    size: ScalingUtils.getResponsiveFontSize(16),
                    color: Colors.blue,
                  ),
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(12),
                    fontWeight: FontWeight.w600,
                    color: Colors.blue,
                  ),
                  dropdownColor: Colors.white,
                  borderRadius: BorderRadius.circular(
                    ScalingUtils.screenWidth * 0.02,
                  ),
                  elevation: 2,
                  items: [
                    DropdownMenuItem(
                      value: TimeRange.pastWeek,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: ScalingUtils.screenWidth * 0.01,
                        ),
                        child: Text(
                          'Past Week',
                          style: GoogleFonts.poppins(
                            fontSize: ScalingUtils.getResponsiveFontSize(11),
                            fontWeight: FontWeight.w600,
                            color: Colors.blue,
                          ),
                        ),
                      ),
                    ),
                    DropdownMenuItem(
                      value: TimeRange.thisWeek,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: ScalingUtils.screenWidth * 0.01,
                        ),
                        child: Text(
                          'This Week',
                          style: GoogleFonts.poppins(
                            fontSize: ScalingUtils.getResponsiveFontSize(11),
                            fontWeight: FontWeight.w600,
                            color: Colors.blue,
                          ),
                        ),
                      ),
                    ),
                    DropdownMenuItem(
                      value: TimeRange.pastTwoWeeks,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: ScalingUtils.screenWidth * 0.01,
                        ),
                        child: Text(
                          'Past 2 Weeks',
                          style: GoogleFonts.poppins(
                            fontSize: ScalingUtils.getResponsiveFontSize(11),
                            fontWeight: FontWeight.w600,
                            color: Colors.blue,
                          ),
                        ),
                      ),
                    ),
                  ],
                  onChanged: (TimeRange? newValue) {
                    if (newValue != null) {
                      _updateTimeRange(newValue);
                    }
                  },
                ),
              ),
            ],
          ),
          SizedBox(
            height:
                ScalingUtils.screenHeight *
                ScalingUtils.scaledSmallSpacingFactor,
          ),
          Text(
            'Based on $_timeRangeLabel\'s habits',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(12),
              color: Colors.blueGrey[600],
              fontStyle: FontStyle.italic,
            ),
          ),
          SizedBox(
            height:
                ScalingUtils.screenHeight *
                ScalingUtils.scaledSmallSpacingFactor,
          ),
          Container(height: 1, color: Colors.blue[100]),
          SizedBox(
            height:
                ScalingUtils.screenHeight *
                ScalingUtils.scaledMediumSpacingFactor,
          ),

          if (_isLoading)
            _buildLoadingWidget()
          else if (_suggestions.isEmpty)
            _buildNoDataWidget()
          else
            Column(
              children: [
                // Meal Habits Summary FIRST
                if (_detailedHabits.isNotEmpty) ...[
                  _buildHabitsSummary(),
                  SizedBox(height: ScalingUtils.screenHeight * 0.03),
                ],

                // Main suggestion (usually about unrecorded meals)
                _buildSuggestionCard(_suggestions[0]),

                SizedBox(height: ScalingUtils.screenHeight * 0.03),

                // Additional suggestions
                if (_suggestions.length > 1) _buildAdditionalSuggestions(),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildHabitsSummary() {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(
        ScalingUtils.screenWidth * ScalingUtils.scaledCardPaddingFactor,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(ScalingUtils.screenWidth * 0.04),
        border: Border.all(color: Colors.blue[100]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.assessment,
                size: ScalingUtils.getResponsiveFontSize(16),
                color: Colors.blue[700],
              ),
              SizedBox(width: ScalingUtils.screenWidth * 0.02),
              Text(
                'Your Meal Habits Summary',
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(15),
                  fontWeight: FontWeight.w600,
                  color: Colors.blue[800],
                ),
              ),
              SizedBox(width: ScalingUtils.screenWidth * 0.02),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: ScalingUtils.screenWidth * 0.02,
                  vertical: ScalingUtils.screenHeight * 0.002,
                ),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _timeRangeLabel,
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(11),
                    fontWeight: FontWeight.w600,
                    color: Colors.blue,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: ScalingUtils.screenHeight * 0.015),

          // Habit items - show patterns first, then unrecorded, then skipped
          Column(
            children: _getSortedHabits()
                .take(4) // Show up to 4 habits in summary
                .map((habit) => _buildHabitItem(habit))
                .toList(),
          ),

          if (_detailedHabits.length > 4)
            TextButton(
              onPressed: () => _showDetailedHabits(),
              child: Text(
                'View all ${_detailedHabits.length} habits →',
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(13),
                  color: Colors.blue,
                ),
              ),
            ),
        ],
      ),
    );
  }

  // Updated _buildHabitItem method:
  Widget _buildHabitItem(MealHabit habit) {
    return Container(
      margin: EdgeInsets.only(bottom: ScalingUtils.screenHeight * 0.01),
      padding: EdgeInsets.all(
        ScalingUtils.screenWidth * ScalingUtils.scaledCardPaddingFactor * 0.8,
      ),
      decoration: BoxDecoration(
        color: _getSeverityColor(habit.severity).withOpacity(0.1),
        borderRadius: BorderRadius.circular(ScalingUtils.screenWidth * 0.03),
        border: Border.all(
          color: _getSeverityColor(habit.severity).withOpacity(0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  habit.type,
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(14),
                    fontWeight: FontWeight.w600,
                    color: _getSeverityColor(habit.severity),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              SizedBox(width: ScalingUtils.screenWidth * 0.02),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: ScalingUtils.screenWidth * 0.02,
                  vertical: ScalingUtils.screenHeight * 0.002,
                ),
                decoration: BoxDecoration(
                  color: _getSeverityColor(habit.severity).withOpacity(0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  habit.severity,
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(11),
                    fontWeight: FontWeight.w600,
                    color: _getSeverityColor(habit.severity),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: ScalingUtils.screenHeight * 0.005),
          Text(
            habit.description,
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(13),
              color: Colors.grey[700],
            ),
          ),
          if (habit.pattern.isNotEmpty) ...[
            SizedBox(height: ScalingUtils.screenHeight * 0.005),
            Wrap(
              spacing: ScalingUtils.screenWidth * 0.01,
              runSpacing: ScalingUtils.screenHeight * 0.005,
              children: habit.pattern
                  .map(
                    (pattern) => Chip(
                      label: Text(
                        pattern,
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(11),
                        ),
                      ),
                      backgroundColor: Colors.grey[100],
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  Color _getSeverityColor(String severity) {
    switch (severity.toLowerCase()) {
      case 'high':
        return Colors.red;
      case 'moderate':
        return Colors.orange;
      case 'adjust':
        return Colors.amber;
      case 'monitor':
        return Colors.blue;
      case 'good':
        return Colors.green;
      case 'low':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  Widget _buildLoadingWidget() {
    return Container(
      height: ScalingUtils.screenHeight * 0.18,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(ScalingUtils.screenWidth * 0.035),
        color: Colors.white,
      ),
      padding: EdgeInsets.all(ScalingUtils.screenWidth * 0.04),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: ScalingUtils.screenWidth * 0.08,
              height: ScalingUtils.screenWidth * 0.08,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: const Color(0xFF1A73E8),
              ),
            ),
            SizedBox(height: ScalingUtils.screenHeight * 0.02),
            Text(
              'Analyzing your habits...',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(13.5),
                color: Colors.blueGrey[600],
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoDataWidget() {
    return Container(
      height: ScalingUtils.screenHeight * 0.18,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(ScalingUtils.screenWidth * 0.035),
        color: Colors.white,
      ),
      padding: EdgeInsets.all(ScalingUtils.screenWidth * 0.04),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.analytics_outlined,
              size: ScalingUtils.screenWidth * 0.09,
              color: Colors.blueGrey[300],
            ),
            SizedBox(height: ScalingUtils.screenHeight * 0.015),
            Text(
              'Log more meals to get suggestions',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(13.5),
                color: Colors.blueGrey[600],
                fontWeight: FontWeight.w500,
              ),
            ),
            SizedBox(height: ScalingUtils.screenHeight * 0.008),
            Text(
              textAlign: TextAlign.center,
              'Start by logging your meals today',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(12),
                color: Colors.blueGrey[400],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuggestionCard(Suggestion suggestion) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(
        ScalingUtils.screenWidth * ScalingUtils.scaledCardPaddingFactor * 1.2,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(ScalingUtils.screenWidth * 0.04),
        border: Border.all(color: suggestion.color.withOpacity(0.3), width: 2),
        boxShadow: [
          BoxShadow(
            color: suggestion.color.withOpacity(0.1),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: EdgeInsets.all(
                      ScalingUtils.screenWidth *
                          ScalingUtils.scaledSidePaddingFactor *
                          0.2,
                    ),
                    decoration: BoxDecoration(
                      color: suggestion.color.withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      suggestion.icon,
                      size: ScalingUtils.getResponsiveFontSize(18),
                      color: suggestion.color,
                    ),
                  ),
                  SizedBox(width: ScalingUtils.screenWidth * 0.03),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        suggestion.title,
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(16),
                          fontWeight: FontWeight.w700,
                          color: suggestion.color,
                        ),
                      ),
                      if (suggestion.priority == Priority.high)
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: ScalingUtils.screenWidth * 0.02,
                            vertical: ScalingUtils.screenHeight * 0.003,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.red[50],
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'Important',
                            style: GoogleFonts.poppins(
                              fontSize: ScalingUtils.getResponsiveFontSize(10),
                              fontWeight: FontWeight.w600,
                              color: Colors.red,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: ScalingUtils.screenWidth * 0.025,
                  vertical: ScalingUtils.screenHeight * 0.005,
                ),
                decoration: BoxDecoration(
                  color: suggestion.color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  suggestion.type.displayName,
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(11),
                    fontWeight: FontWeight.w600,
                    color: suggestion.color,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: ScalingUtils.screenHeight * 0.015),
          Text(
            suggestion.message,
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(14),
              color: Colors.grey[800],
              height: 1.5,
            ),
          ),
          if (suggestion.evidence.isNotEmpty) ...[
            SizedBox(height: ScalingUtils.screenHeight * 0.01),
            Wrap(
              spacing: 5,
              runSpacing: 5,
              children: suggestion.evidence
                  .map(
                    (evidence) => Chip(
                      label: Text(
                        evidence,
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(10),
                        ),
                      ),
                      backgroundColor: suggestion.color.withOpacity(0.1),
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                  .toList(),
            ),
          ],
          SizedBox(height: ScalingUtils.screenHeight * 0.02),
          Container(width: double.infinity, height: 1, color: Colors.grey[200]),
          SizedBox(height: ScalingUtils.screenHeight * 0.015),
          Text(
            'Try these tips:',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(14),
              fontWeight: FontWeight.w600,
              color: suggestion.color,
            ),
          ),
          SizedBox(height: ScalingUtils.screenHeight * 0.01),
          Column(
            children: suggestion.tips.asMap().entries.map((entry) {
              final index = entry.key;
              final tip = entry.value;
              return Padding(
                padding: EdgeInsets.only(
                  bottom: ScalingUtils.screenHeight * 0.01,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: ScalingUtils.getResponsiveFontSize(20),
                      height: ScalingUtils.getResponsiveFontSize(20),
                      decoration: BoxDecoration(
                        color: suggestion.color.withOpacity(0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          '${index + 1}',
                          style: GoogleFonts.poppins(
                            fontSize: ScalingUtils.getResponsiveFontSize(11),
                            fontWeight: FontWeight.w700,
                            color: suggestion.color,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: ScalingUtils.screenWidth * 0.03),
                    Expanded(
                      child: Text(
                        tip,
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(13),
                          color: Colors.grey[700],
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildAdditionalSuggestions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Additional Tips',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(14),
            fontWeight: FontWeight.w600,
            color: Colors.blueGrey[700],
          ),
        ),
        SizedBox(height: ScalingUtils.screenHeight * 0.01),
        ..._suggestions
            .sublist(1)
            .map((suggestion) => _buildCompactSuggestion(suggestion)),
      ],
    );
  }

  Widget _buildCompactSuggestion(Suggestion suggestion) {
    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(bottom: ScalingUtils.screenHeight * 0.01),
      padding: EdgeInsets.all(
        ScalingUtils.screenWidth * ScalingUtils.scaledCardPaddingFactor,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.8),
        borderRadius: BorderRadius.circular(ScalingUtils.screenWidth * 0.03),
        border: Border.all(color: suggestion.color.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                suggestion.icon,
                size: ScalingUtils.getResponsiveFontSize(16),
                color: suggestion.color,
              ),
              SizedBox(width: ScalingUtils.screenWidth * 0.03),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      suggestion.title,
                      style: GoogleFonts.poppins(
                        fontSize: ScalingUtils.getResponsiveFontSize(13),
                        fontWeight: FontWeight.w600,
                        color: suggestion.color,
                      ),
                    ),
                    SizedBox(height: ScalingUtils.screenHeight * 0.005),
                    Text(
                      suggestion.message,
                      style: GoogleFonts.poppins(
                        fontSize: ScalingUtils.getResponsiveFontSize(12),
                        color: Colors.grey[700],
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (suggestion.evidence.isNotEmpty) ...[
                      SizedBox(height: ScalingUtils.screenHeight * 0.005),
                      Text(
                        'Based on: ${suggestion.evidence.join(', ')}',
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(10),
                          color: Colors.grey[600],
                          fontStyle: FontStyle.italic,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showDetailedHabits() {
    // Group habits by type for better organization
    final patternHabits = _detailedHabits
        .where((h) => h.type.contains('Pattern'))
        .toList();
    final unrecordedHabits = _detailedHabits
        .where((h) => h.type.contains('Unrecorded'))
        .toList();
    final skippedHabits = _detailedHabits
        .where((h) => h.type.contains('Skipped'))
        .toList();
    final otherHabits = _detailedHabits
        .where(
          (h) =>
              !h.type.contains('Pattern') &&
              !h.type.contains('Unrecorded') &&
              !h.type.contains('Skipped'),
        )
        .toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.85,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(20),
            topRight: Radius.circular(20),
          ),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Detailed Habits Analysis ($_timeRangeLabel)',
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(18),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            SizedBox(height: ScalingUtils.screenHeight * 0.02),

            Expanded(
              child: ListView(
                children: [
                  if (patternHabits.isNotEmpty) ...[
                    _buildHabitsSection(
                      'Meal Patterns',
                      patternHabits,
                      Colors.green,
                    ),
                    SizedBox(height: ScalingUtils.screenHeight * 0.02),
                  ],

                  if (unrecordedHabits.isNotEmpty) ...[
                    _buildHabitsSection(
                      'Unrecorded Meals',
                      unrecordedHabits,
                      Colors.blueGrey,
                    ),
                    SizedBox(height: ScalingUtils.screenHeight * 0.02),
                  ],

                  if (skippedHabits.isNotEmpty) ...[
                    _buildHabitsSection(
                      'Skipped Meals',
                      skippedHabits,
                      Colors.red,
                    ),
                    SizedBox(height: ScalingUtils.screenHeight * 0.02),
                  ],

                  if (otherHabits.isNotEmpty) ...[
                    _buildHabitsSection(
                      'Other Habits',
                      otherHabits,
                      Colors.orange,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHabitsSection(
    String title,
    List<MealHabit> habits,
    Color color,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(width: 4, height: 20, color: color),
            SizedBox(width: 8),
            Text(
              title,
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(16),
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
        SizedBox(height: 8),
        ...habits.map(
          (habit) => Card(
            margin: EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: Container(
                padding: EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _getSeverityColor(habit.severity).withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _getHabitIcon(habit.type),
                  size: 20,
                  color: _getSeverityColor(habit.severity),
                ),
              ),
              title: Text(
                habit.type,
                style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(height: 4),
                  Text(habit.description),
                  if (habit.pattern.isNotEmpty) ...[
                    SizedBox(height: 8),
                    Wrap(
                      spacing: 4,
                      children: habit.pattern
                          .map(
                            (p) => Chip(
                              label: Text(p),
                              visualDensity: VisualDensity.compact,
                              backgroundColor: Colors.grey[100],
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ],
              ),
              trailing: Chip(
                label: Text(habit.severity),
                backgroundColor: _getSeverityColor(
                  habit.severity,
                ).withOpacity(0.2),
                labelStyle: TextStyle(
                  color: _getSeverityColor(habit.severity),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  IconData _getHabitIcon(String habitType) {
    if (habitType.contains('Skipped')) return Icons.no_meals;
    if (habitType.contains('Unrecorded')) return Icons.edit_note;
    if (habitType.contains('Pattern')) return Icons.timeline;
    if (habitType.contains('Time')) return Icons.schedule;
    return Icons.restaurant;
  }
}
