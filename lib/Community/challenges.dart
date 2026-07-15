import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import '../scaling_utils.dart';

class ChallengesPage extends StatefulWidget {
  const ChallengesPage({super.key});

  @override
  State<ChallengesPage> createState() => _ChallengesPageState();
}

class _ChallengesPageState extends State<ChallengesPage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final Map<String, String> _challengePlaceholders = {
    'fitness':
        'https://images.unsplash.com/photo-1536922246289-88c42f957773?w=800&q=80',
    'health':
        'https://images.unsplash.com/photo-1535914254981-b5012eebbd15?w=800&q=80',
    'nutrition':
        'https://images.unsplash.com/photo-1490818387583-1baba5e638af?w=800&q=80',
    'mindfulness':
        'https://images.unsplash.com/photo-1544367567-0f2fcb009e0b?w=800&q=80',
    'productivity':
        'https://images.unsplash.com/photo-1454165804606-c3d57bc86b40?w=800&q=80',
    'learning':
        'https://images.unsplash.com/photo-1503676260728-1c00da094a0b?w=800&q=80',
    'social':
        'https://images.unsplash.com/photo-1529156069898-49953e39b3ac?w=800&q=80',
  };

  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    ScalingUtils.initializeWithContext(context);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F5F5),
        appBar: AppBar(
          title: Text(
            'Challenges',
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w600,
              color: Colors.black,
              fontSize: ScalingUtils.getResponsiveFontSize(18),
            ),
          ),
          backgroundColor: Colors.white,
          elevation: 0,
          leading: IconButton(
            icon: Icon(
              Icons.arrow_back,
              color: Colors.black,
              size: ScalingUtils.getResponsiveDimension(24),
            ),
            onPressed: () => Navigator.pop(context),
          ),
          bottom: TabBar(
            tabs: [
              Tab(text: 'Active'),
              Tab(text: 'My Challenges'),
            ],
          ),
        ),
        body: TabBarView(
          children: [_buildActiveChallengesTab(), _buildMyChallengesTab()],
        ),
      ),
    );
  }

  Widget _buildMyChallengesTab() {
    final userId = _auth.currentUser?.uid;
    if (userId == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.person, size: 64, color: Colors.grey),
            SizedBox(height: 16),
            Text(
              'Please sign in to view your challenges',
              style: TextStyle(fontSize: 16, color: Colors.grey),
            ),
            SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                // Navigate to login
              },
              child: Text('Sign In'),
            ),
          ],
        ),
      );
    }

    return StreamBuilder<QuerySnapshot>(
      stream: _firestore
          .collection('users')
          .doc(userId)
          .collection('joinedChallenges')
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final myChallenges = snapshot.data!.docs;

        return Column(
          children: [
            // Achievements Section
            Padding(
              padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16)),
              child: _buildAchievementsSection(userId),
            ),

            // My Challenges List
            Expanded(
              child: myChallenges.isEmpty
                  ? Center(
                      child: Text(
                        'You haven\'t joined any challenges yet',
                        style: TextStyle(color: Colors.grey),
                      ),
                    )
                  : ListView.builder(
                      padding: EdgeInsets.all(
                        ScalingUtils.getResponsiveDimension(16),
                      ),
                      itemCount: myChallenges.length,
                      itemBuilder: (context, index) {
                        final challengeDoc = myChallenges[index];
                        return FutureBuilder<DocumentSnapshot>(
                          future: _firestore
                              .collection('challenges')
                              .doc(challengeDoc['challengeId'])
                              .get(),
                          builder: (context, challengeSnapshot) {
                            if (!challengeSnapshot.hasData) {
                              return SizedBox.shrink();
                            }
                            final challenge =
                                challengeSnapshot.data!.data()
                                    as Map<String, dynamic>;
                            return _buildChallengeCard(
                              challengeDoc['challengeId'],
                              challenge,
                              true,
                              userProgress: challengeDoc['progress'] ?? 0.0,
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildActiveChallengesTab() {
    return StreamBuilder<QuerySnapshot>(
      stream: _firestore
          .collection('challenges')
          .where(
            'endDate',
            isGreaterThanOrEqualTo: Timestamp.fromDate(DateTime.now()),
          )
          .orderBy('endDate')
          .limit(20)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final challenges = snapshot.data!.docs;

        return SingleChildScrollView(
          padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Text(
                'Join Community Challenges',
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(24),
                  fontWeight: FontWeight.bold,
                  color: const Color.fromARGB(255, 255, 120, 52),
                ),
              ),
              SizedBox(height: ScalingUtils.getResponsiveDimension(8)),
              Text(
                'Complete challenges, earn badges, and compete with friends!',
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(14),
                  color: Colors.grey[600],
                ),
              ),
              SizedBox(height: ScalingUtils.getResponsiveDimension(24)),

              // Challenges List
              if (challenges.isEmpty)
                Center(
                  child: Text(
                    'No active challenges',
                    style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(16),
                      color: Colors.grey,
                    ),
                  ),
                )
              else
                ...challenges.map((doc) {
                  final challenge = doc.data() as Map<String, dynamic>;
                  return _buildChallengeCard(doc.id, challenge, false);
                }),
            ],
          ),
        );
      },
    );
  }

  Widget _buildChallengeCard(
    String challengeId,
    Map<String, dynamic> challenge,
    bool isJoined, {
    double userProgress = 0.0,
  }) {
    final endDate = (challenge['endDate'] as Timestamp).toDate();
    final daysLeft = endDate.difference(DateTime.now()).inDays;
    final iconData = _getIconData(challenge['icon'] ?? 'restaurant');
    final color = _parseColor(challenge['color']) ?? Colors.green;
    final progress = isJoined ? userProgress : (challenge['progress'] ?? 0.0);
    final uploadedImageUrl = challenge['imageUrl'] as String?;
    final placeholderUrl =
        (uploadedImageUrl != null && uploadedImageUrl.startsWith('http'))
        ? uploadedImageUrl
        : _getChallengePlaceholder(challenge['title'] ?? '');

    return Container(
      margin: EdgeInsets.only(bottom: ScalingUtils.getResponsiveDimension(16)),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(16),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.2),
            spreadRadius: 1,
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(16),
        ),
        child: Stack(
          children: [
            // Background Image with Gradient Overlay
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.black.withOpacity(0.6),
                    Colors.black.withOpacity(0.8),
                  ],
                ),
              ),
              child: Image.network(
                placeholderUrl,
                height: ScalingUtils.getResponsiveDimension(180),
                width: double.infinity,
                fit: BoxFit.cover,
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return Container(
                    height: ScalingUtils.getResponsiveDimension(180),
                    color: color.withOpacity(0.2),
                    child: Center(
                      child: CircularProgressIndicator(
                        valueColor: AlwaysStoppedAnimation<Color>(color),
                      ),
                    ),
                  );
                },
                errorBuilder: (context, error, stackTrace) {
                  return Container(
                    height: ScalingUtils.getResponsiveDimension(180),
                    color: color.withOpacity(0.3),
                    child: Icon(
                      iconData,
                      size: ScalingUtils.getResponsiveDimension(40),
                      color: color,
                    ),
                  );
                },
              ),
            ),

            // Content Overlay
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withOpacity(0.6),
                      Colors.black.withOpacity(0.9),
                    ],
                    stops: [0.0, 0.4, 1.0],
                  ),
                ),
                child: Padding(
                  padding: EdgeInsets.all(
                    ScalingUtils.getResponsiveDimension(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Icon Badge
                          Container(
                            padding: EdgeInsets.all(
                              ScalingUtils.getResponsiveDimension(8),
                            ),
                            decoration: BoxDecoration(
                              color: color.withOpacity(0.9),
                              borderRadius: BorderRadius.circular(
                                ScalingUtils.getResponsiveDimension(12),
                              ),
                            ),
                            child: Icon(
                              iconData,
                              color: Colors.white,
                              size: ScalingUtils.getResponsiveDimension(24),
                            ),
                          ),
                          SizedBox(
                            width: ScalingUtils.getResponsiveDimension(12),
                          ),

                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        challenge['title'] ??
                                            'Untitled Challenge',
                                        style: GoogleFonts.poppins(
                                          fontSize:
                                              ScalingUtils.getResponsiveFontSize(
                                                18,
                                              ),
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    SizedBox(
                                      width:
                                          ScalingUtils.getResponsiveDimension(
                                            8,
                                          ),
                                    ),
                                    Container(
                                      padding: EdgeInsets.symmetric(
                                        horizontal:
                                            ScalingUtils.getResponsiveDimension(
                                              12,
                                            ),
                                        vertical:
                                            ScalingUtils.getResponsiveDimension(
                                              6,
                                            ),
                                      ),
                                      decoration: BoxDecoration(
                                        color: daysLeft <= 1
                                            ? Colors.red.withOpacity(0.9)
                                            : Colors.orange.withOpacity(0.9),
                                        borderRadius: BorderRadius.circular(
                                          ScalingUtils.getResponsiveDimension(
                                            20,
                                          ),
                                        ),
                                      ),
                                      child: Text(
                                        '$daysLeft days',
                                        style: GoogleFonts.poppins(
                                          fontSize:
                                              ScalingUtils.getResponsiveFontSize(
                                                10,
                                              ),
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                SizedBox(
                                  height: ScalingUtils.getResponsiveDimension(
                                    6,
                                  ),
                                ),
                                Text(
                                  '${challenge['participants'] ?? 0} participants',
                                  style: GoogleFonts.poppins(
                                    fontSize:
                                        ScalingUtils.getResponsiveFontSize(12),
                                    color: Colors.white.withOpacity(0.8),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: ScalingUtils.getResponsiveDimension(12)),

                      // Challenge Description
                      Text(
                        challenge['description'] ?? 'No description available',
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(14),
                          color: Colors.white.withOpacity(0.9),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      SizedBox(height: ScalingUtils.getResponsiveDimension(16)),

                      // Progress Section
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '${(progress * 100).toInt()}% Complete',
                                style: GoogleFonts.poppins(
                                  fontSize: ScalingUtils.getResponsiveFontSize(
                                    12,
                                  ),
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                              Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal:
                                      ScalingUtils.getResponsiveDimension(12),
                                  vertical: ScalingUtils.getResponsiveDimension(
                                    6,
                                  ),
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(
                                    ScalingUtils.getResponsiveDimension(20),
                                  ),
                                ),
                                child: Text(
                                  challenge['reward'] ?? 'No reward',
                                  style: GoogleFonts.poppins(
                                    fontSize:
                                        ScalingUtils.getResponsiveFontSize(11),
                                    fontWeight: FontWeight.w600,
                                    color: Colors.amberAccent,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(
                            height: ScalingUtils.getResponsiveDimension(8),
                          ),

                          // Progress Bar
                          Stack(
                            children: [
                              Container(
                                height: ScalingUtils.getResponsiveDimension(8),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(
                                    ScalingUtils.getResponsiveDimension(4),
                                  ),
                                ),
                              ),
                              Container(
                                height: ScalingUtils.getResponsiveDimension(8),
                                width:
                                    MediaQuery.of(context).size.width *
                                    progress,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [color, color.withOpacity(0.7)],
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    ScalingUtils.getResponsiveDimension(4),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      SizedBox(height: ScalingUtils.getResponsiveDimension(16)),

                      // Action Button
                      SizedBox(
                        width: double.infinity,
                        child: isJoined
                            ? ElevatedButton(
                                onPressed: () =>
                                    _updateProgress(challengeId, challenge),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.white.withOpacity(
                                    0.9,
                                  ),
                                  foregroundColor: color,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      ScalingUtils.getResponsiveDimension(12),
                                    ),
                                  ),
                                  padding: EdgeInsets.symmetric(
                                    vertical:
                                        ScalingUtils.getResponsiveDimension(14),
                                  ),
                                  elevation: 2,
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.trending_up,
                                      size: ScalingUtils.getResponsiveDimension(
                                        18,
                                      ),
                                    ),
                                    SizedBox(
                                      width:
                                          ScalingUtils.getResponsiveDimension(
                                            8,
                                          ),
                                    ),
                                    Text(
                                      'UPDATE PROGRESS',
                                      style: GoogleFonts.poppins(
                                        fontWeight: FontWeight.w700,
                                        fontSize:
                                            ScalingUtils.getResponsiveFontSize(
                                              14,
                                            ),
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : ElevatedButton(
                                onPressed: () =>
                                    _joinChallenge(challengeId, challenge),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color.fromARGB(
                                    255,
                                    255,
                                    120,
                                    52,
                                  ),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      ScalingUtils.getResponsiveDimension(12),
                                    ),
                                  ),
                                  padding: EdgeInsets.symmetric(
                                    vertical:
                                        ScalingUtils.getResponsiveDimension(14),
                                  ),
                                  elevation: 2,
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.add_circle_outline,
                                      size: ScalingUtils.getResponsiveDimension(
                                        18,
                                      ),
                                    ),
                                    SizedBox(
                                      width:
                                          ScalingUtils.getResponsiveDimension(
                                            8,
                                          ),
                                    ),
                                    Text(
                                      'JOIN CHALLENGE',
                                      style: GoogleFonts.poppins(
                                        fontWeight: FontWeight.w700,
                                        fontSize:
                                            ScalingUtils.getResponsiveFontSize(
                                              14,
                                            ),
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Joined Badge
            if (isJoined)
              Positioned(
                top: 12,
                right: 12,
                child: Container(
                  padding: EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.9),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.2),
                        blurRadius: 4,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.check_circle,
                    color: Colors.white,
                    size: ScalingUtils.getResponsiveDimension(18),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _getChallengePlaceholder(String title) {
    final lowerTitle = title.toLowerCase();

    if (lowerTitle.contains('fitness') ||
        lowerTitle.contains('workout') ||
        lowerTitle.contains('exercise')) {
      return _challengePlaceholders['fitness']!;
    } else if (lowerTitle.contains('health') ||
        lowerTitle.contains('wellness')) {
      return _challengePlaceholders['health']!;
    } else if (lowerTitle.contains('nutrition') ||
        lowerTitle.contains('diet') ||
        lowerTitle.contains('food')) {
      return _challengePlaceholders['nutrition']!;
    } else if (lowerTitle.contains('mindfulness') ||
        lowerTitle.contains('meditation') ||
        lowerTitle.contains('yoga')) {
      return _challengePlaceholders['mindfulness']!;
    } else if (lowerTitle.contains('productivity') ||
        lowerTitle.contains('focus')) {
      return _challengePlaceholders['productivity']!;
    } else if (lowerTitle.contains('learn') || lowerTitle.contains('study')) {
      return _challengePlaceholders['learning']!;
    } else if (lowerTitle.contains('social') ||
        lowerTitle.contains('community')) {
      return _challengePlaceholders['social']!;
    } else {
      return 'https://images.unsplash.com/photo-1542744173-8e7e53415bb0?w=800&q=80';
    }
  }

  Widget _buildAchievementsSection(String userId) {
    return StreamBuilder<DocumentSnapshot>(
      stream: _firestore.collection('users').doc(userId).snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return Container();
        }

        final userData = snapshot.data!.data() as Map<String, dynamic>?;
        final badges = userData?['badges'] ?? [];
        final totalPoints = userData?['points'] ?? 0;

        return Container(
          padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16)),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(
              ScalingUtils.getResponsiveDimension(16),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.grey.withOpacity(0.1),
                spreadRadius: 2,
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Icon(
                    Icons.emoji_events,
                    color: Colors.amber,
                    size: ScalingUtils.getResponsiveDimension(24),
                  ),
                  SizedBox(width: ScalingUtils.getResponsiveDimension(8)),
                  Text(
                    'Your Achievements',
                    style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(18),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Spacer(),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade100,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '$totalPoints pts',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.orange.shade800,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: ScalingUtils.getResponsiveDimension(16)),
              if (badges.isEmpty)
                Text(
                  'Complete challenges to earn badges!',
                  style: TextStyle(color: Colors.grey),
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: _getCrossAxisCount(),
                    crossAxisSpacing: ScalingUtils.getResponsiveDimension(16),
                    mainAxisSpacing: ScalingUtils.getResponsiveDimension(16),
                    childAspectRatio: _getBadgeAspectRatio(),
                  ),
                  itemCount: badges.length,
                  itemBuilder: (context, index) {
                    final badge = badges[index];
                    return _buildBadgeItem(badge);
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBadgeItem(Map<String, dynamic> badge) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            _parseColor(badge['color']) ?? Colors.blue,
            (_parseColor(badge['color']) ?? Colors.blue).withOpacity(0.7),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 6,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(12)),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              _getIconData(badge['icon']),
              color: Colors.white,
              size: ScalingUtils.getResponsiveDimension(32),
            ),
            SizedBox(height: ScalingUtils.getResponsiveDimension(8)),
            Text(
              badge['name'],
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(12),
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
              textAlign: TextAlign.center,
              maxLines: 2,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _joinChallenge(
    String challengeId,
    Map<String, dynamic> challenge,
  ) async {
    final user = _auth.currentUser;
    if (user == null) {
      _showAuthRequiredDialog();
      return;
    }

    try {
      // Add user to challenge participants
      await _firestore.collection('challenges').doc(challengeId).update({
        'participants': FieldValue.increment(1),
        'joinedUsers': FieldValue.arrayUnion([user.uid]),
      });

      // Add challenge to user's joined challenges
      await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('joinedChallenges')
          .doc(challengeId)
          .set({
            'challengeId': challengeId,
            'joinedAt': FieldValue.serverTimestamp(),
            'progress': 0.0,
            'title': challenge['title'],
            'endDate': challenge['endDate'],
          });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Joined "${challenge['title'] ?? 'the challenge'}"!'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to join challenge: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _updateProgress(
    String challengeId,
    Map<String, dynamic> challenge,
  ) async {
    final user = _auth.currentUser;
    if (user == null) return;

    double sliderValue = 50;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            'Update Progress',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'How much of "${challenge['title'] ?? 'this challenge'}" have you completed?',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  color: Colors.grey[700],
                ),
              ),
              SizedBox(height: ScalingUtils.getResponsiveDimension(16)),
              Text(
                '${sliderValue.toInt()}%',
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(28),
                  fontWeight: FontWeight.w700,
                  color: const Color.fromARGB(255, 255, 120, 52),
                ),
              ),
              Slider(
                value: sliderValue,
                onChanged: (value) => setDialogState(() => sliderValue = value),
                min: 0,
                max: 100,
                divisions: 20,
                activeColor: const Color.fromARGB(255, 255, 120, 52),
                label: '${sliderValue.toInt()}%',
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Cancel', style: GoogleFonts.poppins()),
            ),
            ElevatedButton(
              onPressed: () async {
                final progressDecimal = sliderValue / 100.0;
                await _firestore
                    .collection('users')
                    .doc(user.uid)
                    .collection('joinedChallenges')
                    .doc(challengeId)
                    .update({
                      'progress': progressDecimal,
                      'lastUpdated': FieldValue.serverTimestamp(),
                    });
                if (mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Progress updated to ${sliderValue.toInt()}%!',
                      ),
                      backgroundColor: Colors.green,
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color.fromARGB(255, 255, 120, 52),
              ),
              child: Text(
                'Save',
                style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showAuthRequiredDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Authentication Required'),
        content: Text('Please sign in to join challenges.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              // Navigate to login page
            },
            child: Text('Sign In'),
          ),
        ],
      ),
    );
  }

  // Helper methods
  IconData _getIconData(String iconName) {
    switch (iconName) {
      case 'restaurant':
        return Icons.restaurant;
      case 'fitness_center':
        return Icons.fitness_center;
      case 'local_drink':
        return Icons.local_drink;
      case 'nightlight_round':
        return Icons.nightlight_round;
      case 'emoji_events':
        return Icons.emoji_events;
      case 'directions_run':
        return Icons.directions_run;
      case 'rocket_launch':
        return Icons.rocket_launch;
      case 'favorite':
        return Icons.favorite;
      case 'trending_up':
        return Icons.trending_up;
      case 'people':
        return Icons.people;
      case 'star':
        return Icons.star;
      default:
        return Icons.help;
    }
  }

  Color? _parseColor(dynamic colorData) {
    if (colorData == null) return null;
    if (colorData is String) {
      try {
        if (colorData.startsWith('0xFF')) {
          return Color(int.parse(colorData));
        } else if (colorData.startsWith('#')) {
          return Color(int.parse(colorData.replaceFirst('#', '0xFF')));
        }
      } catch (e) {
        return null;
      }
    } else if (colorData is int) {
      return Color(colorData);
    }
    return null;
  }

  int _getCrossAxisCount() {
    if (ScalingUtils.screenWidth < 600) {
      return 3;
    } else if (ScalingUtils.screenWidth < 900) {
      return 4;
    } else {
      return 6;
    }
  }

  double _getBadgeAspectRatio() {
    if (ScalingUtils.screenWidth < 600) {
      return 0.8;
    } else {
      return 1.0;
    }
  }
}
