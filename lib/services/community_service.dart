import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:logger/logger.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:io';
import 'dart:async';
import 'user_service.dart';

final logger = Logger();

class CommunityService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  late final CollectionReference _postsCollection = _firestore.collection(
    'posts',
  );
  late final CollectionReference _activitiesCollection = _firestore.collection(
    'activities',
  );

  // Generate a friend code for the current user - FIXED
  Future<Map<String, String>> getUserFriendCode() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception('User not authenticated');

      // Get user document directly by UID (document ID)
      final userDoc = await _firestore.collection('users').doc(user.uid).get();

      if (!userDoc.exists) {
        // Create user document if it doesn't exist
        await UserService.createUserDocument(
          uid: user.uid,
          username: user.displayName ?? 'User${user.uid.substring(0, 6)}',
          email: user.email ?? '',
          isGuest: user.isAnonymous,
        );

        // Get the document again after creation
        final newUserDoc = await _firestore
            .collection('users')
            .doc(user.uid)
            .get();
        final userData = newUserDoc.data() ?? {};
        return {
          'friendCode': userData['friendCode'] as String,
          'status': 'new',
        };
      }

      final userData = userDoc.data() ?? {};
      return {
        'friendCode': userData['friendCode'] as String,
        'status': 'existing',
      };
    } catch (e) {
      logger.e('Error getting friend code: $e');
      rethrow;
    }
  }

  // Update the removeFriend method
  Future<void> removeFriend(String friendId) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;

    try {
      // Delete from current user's friends subcollection
      await _firestore
          .collection('users')
          .doc(currentUser.uid)
          .collection('friends')
          .doc(friendId)
          .delete();

      // Delete current user from friend's friends subcollection
      await _firestore
          .collection('users')
          .doc(friendId)
          .collection('friends')
          .doc(currentUser.uid)
          .delete();

      logger.i('Friend removed successfully');
    } catch (e) {
      logger.e('Error in removeFriend: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>> debugCheckUserFCM(String userId) async {
    try {
      final userDoc = await _firestore.collection('users').doc(userId).get();
      final userData = userDoc.data() ?? {};

      return {
        'hasFcmToken': userData['fcmToken'] != null,
        'fcmToken': userData['fcmToken'],
        'username': userData['username'],
      };
    } catch (e) {
      return {'error': e.toString()};
    }
  }

  Future<Map<String, dynamic>> getUserProfile(String userId) async {
    final doc = await _firestore.collection('users').doc(userId).get();
    return doc.data() ?? {};
  }

  Future<void> testMealSharingWithImage(String userId) async {
    try {
      // Create a test meal image URL
      final testImageUrl =
          'https://images.unsplash.com/photo-1565299624946-b28f40a0ae38?w=800&q=80';

      // Create a test post directly
      await _activitiesCollection.add({
        'userId': userId,
        'username': 'Test User',
        'targetUserId': userId,
        'type': 'meal_post',
        'content': 'Test meal with image from Nutrition',
        'mealType': 'Breakfast',
        'mealImageUrl': testImageUrl,
        'mealImagePath': null,
        'timestamp': FieldValue.serverTimestamp(),
        '_ttl': DateTime.now().add(Duration(days: 1)),
      });

      print('✅ Test meal activity created with image URL: $testImageUrl');
    } catch (e) {
      print('❌ Test error: $e');
    }
  }

  // Add a friend using their friend code - FIXED
  Future<void> addFriendByCode(String friendCode) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) throw Exception('User not authenticated');

    try {
      // Find user by friend code
      final querySnapshot = await _firestore
          .collection('users')
          .where('friendCode', isEqualTo: friendCode)
          .limit(1)
          .get();

      if (querySnapshot.docs.isEmpty) {
        throw Exception('No user found with this friend code');
      }

      final friendDoc = querySnapshot.docs.first;
      final friendData = friendDoc.data();
      final friendId =
          friendData['uid'] ?? friendDoc.id; // Get UID from document

      if (friendId == currentUser.uid) {
        throw Exception('Cannot add yourself as a friend');
      }

      // Check if already friends
      final existingFriend = await _firestore
          .collection('users')
          .doc(currentUser.uid)
          .collection('friends')
          .doc(friendId)
          .get();

      if (existingFriend.exists) {
        throw Exception('Already friends with this user');
      }

      // Get current user's username FIRST
      final currentUserDoc = await _firestore
          .collection('users')
          .doc(currentUser.uid)
          .get();
      final currentUserData = currentUserDoc.data() ?? {};

      // Add to friends subcollection for both users
      final batch = _firestore.batch();

      // Add friend to current user's friends subcollection
      batch.set(
        _firestore
            .collection('users')
            .doc(currentUser.uid)
            .collection('friends')
            .doc(friendId),
        {
          'userId': friendId,
          'username': friendData['username'] ?? 'Friend',
          'addedAt': FieldValue.serverTimestamp(),
        },
      );

      // Add current user to friend's friends subcollection - FIXED
      batch.set(
        _firestore
            .collection('users')
            .doc(friendId)
            .collection('friends')
            .doc(currentUser.uid),
        {
          'userId': currentUser.uid,
          'username':
              currentUserData['username'] ??
              'Friend', // Use current user's username
          'addedAt': FieldValue.serverTimestamp(),
        },
      );

      await batch.commit();

      // Create friend add activity with 1-day TTL
      final now = DateTime.now();
      final ttlTime = now.add(Duration(days: 1));

      await _activitiesCollection.add({
        'type': 'friend_add',
        'userId': currentUser.uid,
        'userName': currentUserData['username'] ?? 'User',
        'content': 'added ${friendData['username']} as a friend!',
        'timestamp': FieldValue.serverTimestamp(),
        'targetUserId': friendId,
        '_ttl': ttlTime,
      });

      logger.i('Friend added successfully');
    } catch (e) {
      logger.e('Error adding friend by code: $e');
      rethrow;
    }
  }

  // Get user's friends - FIXED
  Stream<QuerySnapshot> getUserFriends(String userId) {
    return _firestore
        .collection('users')
        .doc(userId)
        .collection('friends')
        .orderBy('addedAt', descending: true)
        .snapshots();
  }

  // Get friend activities - UPDATED with 1-day filter
  Stream<QuerySnapshot> getFriendActivitiesSimple(String userId) {
    final now = DateTime.now();
    final oneDayAgo = now.subtract(Duration(days: 1));

    return _activitiesCollection
        .where('targetUserId', isEqualTo: userId)
        .where('timestamp', isGreaterThan: Timestamp.fromDate(oneDayAgo))
        .orderBy('timestamp', descending: true)
        .limit(20)
        .snapshots();
  }

  // Add this method for debugging
  Future<void> debugActivities(String userId) async {
    try {
      final snapshot = await _activitiesCollection
          .where('targetUserId', isEqualTo: userId)
          .orderBy('timestamp', descending: true)
          .limit(10)
          .get();

      print(
        '🔍 DEBUG: Found ${snapshot.docs.length} activities for user $userId',
      );

      for (final doc in snapshot.docs) {
        final data = doc.data() as Map<String, dynamic>;
        print('📋 Activity: ${data['type']}');
        print('   - username: ${data['username']}');
        print('   - mealImageUrl: ${data['mealImageUrl']}');
        print('   - mealType: ${data['mealType']}');
        print('   - content: ${data['content']}');
        print('   - targetUserId: ${data['targetUserId']}');
      }
    } catch (e) {
      print('❌ Debug error: $e');
    }
  }

  // Upload meal image to Firebase Storage - ENHANCED with better error handling

  // Add this to CommunityService for debugging
  Future<void> debugActivityImages(String userId) async {
    try {
      final now = DateTime.now();
      final oneDayAgo = now.subtract(Duration(days: 1));

      final activities = await _activitiesCollection
          .where('targetUserId', isEqualTo: userId)
          .where('timestamp', isGreaterThan: Timestamp.fromDate(oneDayAgo))
          .orderBy('timestamp', descending: true)
          .limit(10)
          .get();

      print(
        '🔍 DEBUG: Found ${activities.docs.length} activities for user $userId',
      );

      for (final doc in activities.docs) {
        final data = doc.data() as Map<String, dynamic>;
        print('📋 Activity ID: ${doc.id}');
        print('   - type: ${data['type']}');
        print('   - username: ${data['username']}');
        print('   - mealImageUrl: ${data['mealImageUrl']}');
        print('   - mealImagePath: ${data['mealImagePath']}');
        print('   - mealType: ${data['mealType']}');
        print('   - content: ${data['content']}');
        print('   - targetUserId: ${data['targetUserId']}');
        print('   - has mealImageUrl: ${data['mealImageUrl'] != null}');
        print(
          '   - mealImageUrl is empty: ${data['mealImageUrl']?.isEmpty ?? true}',
        );
        print('   - has mealImagePath: ${data['mealImagePath'] != null}');
        print('   ---');
      }
    } catch (e) {
      print('❌ Debug error: $e');
    }
  }

  // Create a post - UPDATED with proper image handling
  // In community_service.dart
  // Update the createPost method to properly create activities for friends
  // Create a post - UPDATED to also create friend activities
  Future<void> createPost(
    String userId,
    String message,
    String userName, {
    String? mealType,
    String? mealImagePath,
    String? mealImageUrl, // ADD THIS PARAMETER
  }) async {
    try {
      String? imageUrl = mealImageUrl; // Use provided URL if available

      // Upload image if only local path is provided.
      // Wrapped in its own try/catch so a Storage failure (e.g. App Check
      // token rate-limit) does not prevent the text post from being saved.
      if (mealImagePath != null &&
          mealImagePath.isNotEmpty &&
          imageUrl == null) {
        final File imageFile = File(mealImagePath);
        if (imageFile.existsSync()) {
          try {
            final String fileName =
                'community_${DateTime.now().millisecondsSinceEpoch}.jpg';
            final Reference storageRef = FirebaseStorage.instance
                .ref()
                .child('community_posts')
                .child(userId)
                .child(fileName);

            final UploadTask uploadTask = storageRef.putFile(imageFile);
            final TaskSnapshot snapshot = await uploadTask;
            imageUrl = await snapshot.ref.getDownloadURL();
            print('✅ Community image uploaded: $imageUrl');
          } catch (uploadError) {
            // Log but continue — post will be created without the image.
            print(
              '⚠️ Image upload failed (post will be created without image): $uploadError',
            );
          }
        }
      }

      // Create post document in community_posts
      await _firestore.collection('community_posts').add({
        'userId': userId,
        'userName': userName,
        'message': message,
        'imageUrl': imageUrl,
        'mealImagePath': mealImagePath, // STORE LOCAL PATH TOO
        'mealType': mealType,
        'timestamp': FieldValue.serverTimestamp(),
        'type': 'friend_activity',
      });

      print('✅ Community post created successfully');

      // CRITICAL: Also create activities for all friends
      await _createPostActivitiesForFriends(
        userId,
        userName,
        message,
        mealType,
        imageUrl,
        mealImagePath, // PASS LOCAL PATH TOO
      );
    } catch (e) {
      print('❌ Error creating community post: $e');
      rethrow;
    }
  }

  Future<void> _createPostActivitiesForFriends(
    String userId,
    String userName,
    String content,
    String? mealType,
    String? imageUrl,
    String? mealImagePath, // ADD THIS PARAMETER
  ) async {
    try {
      // Get user's friends
      final friendsSnapshot = await _firestore
          .collection('users')
          .doc(userId)
          .collection('friends')
          .get();

      print(
        '👥 Creating post activities for ${friendsSnapshot.docs.length} friends and user',
      );

      final batch = _firestore.batch();
      final now = DateTime.now();
      final ttlTime = now.add(Duration(days: 1));

      // Create activity for the user themselves
      final selfActivityRef = _activitiesCollection.doc();
      final selfActivityData = {
        'userId': userId,
        'username': userName,
        'targetUserId': userId,
        'type': 'post',
        'content': content,
        'mealType': mealType,
        'mealImageUrl': imageUrl, // Network URL
        'mealImagePath': mealImagePath, // Local path
        'timestamp': FieldValue.serverTimestamp(),
        '_ttl': ttlTime,
      };
      batch.set(selfActivityRef, selfActivityData);
      print('   → Created post activity for self: $userId');

      // Create activities for all friends
      for (final friendDoc in friendsSnapshot.docs) {
        final friendData = friendDoc.data();
        final friendUserId = friendData['userId'] ?? friendDoc.id;

        if (friendUserId == userId) continue;

        final activityRef = _activitiesCollection.doc();

        // Create activity data for friend's feed
        final activityData = {
          'userId': userId,
          'username': userName,
          'targetUserId': friendUserId,
          'type': 'post',
          'content': content,
          'mealType': mealType,
          'mealImageUrl': imageUrl, // Network URL
          'mealImagePath': mealImagePath, // Local path
          'timestamp': FieldValue.serverTimestamp(),
          '_ttl': ttlTime,
        };

        batch.set(activityRef, activityData);
        print('   → Created post activity for friend: $friendUserId');
        print('   → Image URL: $imageUrl');
        print('   → Image Path: $mealImagePath');
      }

      await batch.commit();
      final totalActivities = friendsSnapshot.docs.length + 1;
      logger.i(
        'Created post activities for $totalActivities users (friends + self)',
      );

      // Debug: Verify activities were created
      _debugVerifyActivities(userId, content);
    } catch (e) {
      logger.e('Error creating post activities: $e');
      print('❌ Error in _createPostActivitiesForFriends: $e');
    }
  }

  // Helper method to verify activities were created
  Future<void> _debugVerifyActivities(String userId, String content) async {
    try {
      final activities = await _activitiesCollection
          .where('targetUserId', isEqualTo: userId)
          .where('content', isEqualTo: content)
          .limit(1)
          .get();

      print(
        '🔍 DEBUG: Found ${activities.docs.length} activities for user $userId with content: $content',
      );
      if (activities.docs.isNotEmpty) {
        print('✅ SUCCESS: User can see their own post in activity feed');
      } else {
        print('❌ PROBLEM: User cannot see their own post in activity feed');
      }
    } catch (e) {
      print('❌ Debug verification error: $e');
    }
  }

  // Add this to CommunityService for debugging
  Future<void> debugAllActivities(String userId) async {
    try {
      final now = DateTime.now();
      final oneDayAgo = now.subtract(Duration(days: 1));

      // Check activities where user is the target
      final targetActivities = await _activitiesCollection
          .where('targetUserId', isEqualTo: userId)
          .where('timestamp', isGreaterThan: Timestamp.fromDate(oneDayAgo))
          .orderBy('timestamp', descending: true)
          .get();

      print(
        '🎯 ACTIVITIES WHERE USER IS TARGET: ${targetActivities.docs.length}',
      );
      for (final doc in targetActivities.docs) {
        final data = doc.data() as Map<String, dynamic>;
        print(
          '   - Type: ${data['type']}, From: ${data['username']}, Content: ${data['content']}',
        );
      }

      // Check all activities in the system
      final allActivities = await _activitiesCollection
          .where('timestamp', isGreaterThan: Timestamp.fromDate(oneDayAgo))
          .orderBy('timestamp', descending: true)
          .limit(10)
          .get();

      print('📋 ALL RECENT ACTIVITIES: ${allActivities.docs.length}');
      for (final doc in allActivities.docs) {
        final data = doc.data() as Map<String, dynamic>;
        print(
          '   - Type: ${data['type']}, From: ${data['username']}, To: ${data['targetUserId']}, Content: ${data['content']}',
        );
      }
    } catch (e) {
      print('❌ Debug activities error: $e');
    }
  }

  // NEW METHOD: Create meal activity specifically for friend feed

  // In community_service.dart - Add this method
  Stream<QuerySnapshot> getCommunityMealShares() {
    final now = DateTime.now();
    final oneDayAgo = now.subtract(Duration(days: 1));

    return FirebaseFirestore.instance
        .collection('community_shares')
        .where('timestamp', isGreaterThan: Timestamp.fromDate(oneDayAgo))
        .orderBy('timestamp', descending: true)
        .limit(20)
        .snapshots();
  }

  // In community_service.dart - Update _createPostActivitiesForFriends

  Stream<QuerySnapshot> getCommunityPosts() {
    final now = DateTime.now();
    final oneDayAgo = now.subtract(Duration(days: 1));

    return _postsCollection
        .where('timestamp', isGreaterThan: Timestamp.fromDate(oneDayAgo))
        .orderBy('timestamp', descending: true)
        .limit(50)
        .snapshots();
  }

  // Get meal posts specifically
  Stream<QuerySnapshot> getMealPosts() {
    final now = DateTime.now();
    final oneDayAgo = now.subtract(Duration(days: 1));

    return _postsCollection
        .where('type', isEqualTo: 'meal_post')
        .where('timestamp', isGreaterThan: Timestamp.fromDate(oneDayAgo))
        .orderBy('timestamp', descending: true)
        .limit(20)
        .snapshots();
  }

  // Like an activity (toggle)
  Future<bool> likeActivity(String activityId, String userId) async {
    try {
      final docRef = _activitiesCollection.doc(activityId);
      final doc = await docRef.get();
      final data = doc.data() as Map<String, dynamic>? ?? {};
      final likes = Map<String, dynamic>.from(data['likes'] ?? {});

      if (likes.containsKey(userId)) {
        // Unlike
        await docRef.update({'likes.$userId': FieldValue.delete()});
        return false;
      } else {
        // Like
        await docRef.update({'likes.$userId': true});
        return true;
      }
    } catch (e) {
      logger.e('Error toggling like: $e');
      return false;
    }
  }

  // Get order streak for a user (consecutive days with at least 1 order activity)
  Future<int> getOrderStreakForUser(String userId) async {
    try {
      final now = DateTime.now();
      int streak = 0;
      DateTime checkDate = DateTime(now.year, now.month, now.day);

      for (int i = 0; i < 30; i++) {
        final start = Timestamp.fromDate(checkDate);
        final end = Timestamp.fromDate(checkDate.add(const Duration(days: 1)));

        final snap = await _activitiesCollection
            .where('userId', isEqualTo: userId)
            .where('type', isEqualTo: 'order_placed')
            .where('timestamp', isGreaterThanOrEqualTo: start)
            .where('timestamp', isLessThan: end)
            .limit(1)
            .get();

        if (snap.docs.isEmpty) break;
        streak++;
        checkDate = checkDate.subtract(const Duration(days: 1));
      }
      return streak;
    } catch (e) {
      logger.e('Error getting order streak: $e');
      return 0;
    }
  }

  // Create order placed activity for all friends
  Future<void> createOrderActivity({
    required String userId,
    required String userName,
    required String orderSummary,
    String? restaurantName,
    int? itemCount,
  }) async {
    try {
      final friendsSnap = await _firestore
          .collection('users')
          .doc(userId)
          .collection('friends')
          .get();

      final now = DateTime.now();
      final ttl = now.add(const Duration(days: 1));
      final streak = await getOrderStreakForUser(userId);
      final newStreak = streak + 1;

      final batch = _firestore.batch();

      final base = {
        'userId': userId,
        'username': userName,
        'type': 'order_placed',
        'content': orderSummary,
        'restaurantName': restaurantName,
        'itemCount': itemCount,
        'orderStreak': newStreak,
        'timestamp': FieldValue.serverTimestamp(),
        '_ttl': ttl,
      };

      // Self activity
      batch.set(_activitiesCollection.doc(), {...base, 'targetUserId': userId});

      for (final fd in friendsSnap.docs) {
        final friendId = (fd.data())['userId'] ?? fd.id;
        if (friendId == userId) continue;
        batch.set(_activitiesCollection.doc(), {
          ...base,
          'targetUserId': friendId,
        });
      }
      await batch.commit();

      // Post a streak milestone activity if needed
      if (newStreak > 1 && newStreak % 3 == 0) {
        await _createStreakMilestoneActivity(userId, userName, newStreak);
      }
    } catch (e) {
      logger.e('Error creating order activity: $e');
    }
  }

  Future<void> _createStreakMilestoneActivity(
    String userId,
    String userName,
    int streak,
  ) async {
    try {
      final friendsSnap = await _firestore
          .collection('users')
          .doc(userId)
          .collection('friends')
          .get();

      final now = DateTime.now();
      final ttl = now.add(const Duration(days: 1));
      final batch = _firestore.batch();

      final base = {
        'userId': userId,
        'username': userName,
        'type': 'order_streak',
        'content': '$userName is on a $streak-order streak! 🔥',
        'streak': streak,
        'timestamp': FieldValue.serverTimestamp(),
        '_ttl': ttl,
      };

      batch.set(_activitiesCollection.doc(), {...base, 'targetUserId': userId});

      for (final fd in friendsSnap.docs) {
        final friendId = (fd.data())['userId'] ?? fd.id;
        if (friendId == userId) continue;
        batch.set(_activitiesCollection.doc(), {
          ...base,
          'targetUserId': friendId,
        });
      }
      await batch.commit();
    } catch (e) {
      logger.e('Error creating streak milestone: $e');
    }
  }

  // React to activity - UPDATED with TTL
  Future<void> reactToActivity(
    String userId,
    String activityId,
    String emoji,
    String? targetUserId,
  ) async {
    try {
      final now = DateTime.now();
      final ttlTime = now.add(Duration(days: 1));

      await _activitiesCollection.doc(activityId).update({
        'reactions.$userId': emoji,
        'lastUpdated': FieldValue.serverTimestamp(),
      });

      // Create reaction activity with TTL
      if (targetUserId != null && userId != targetUserId) {
        final userDoc = await _firestore.collection('users').doc(userId).get();
        final userName = userDoc.data()?['username'] ?? 'Someone';

        await _activitiesCollection.add({
          'type': 'reaction',
          'userId': userId,
          'userName': userName,
          'content': '$userName reacted with $emoji',
          'timestamp': FieldValue.serverTimestamp(),
          'targetActivityId': activityId,
          'targetUserId': targetUserId,
          '_ttl': ttlTime,
        });
      }
    } catch (e) {
      logger.e('Error reacting to activity: $e');
    }
  }

  // Like a post
  Future<void> likePost(String postId, String userId) async {
    try {
      await _postsCollection.doc(postId).update({
        'likes': FieldValue.increment(1),
        'likedBy.$userId': true,
        'lastUpdated': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      logger.e('Error liking post: $e');
    }
  }

  // Unlike a post
  Future<void> unlikePost(String postId, String userId) async {
    try {
      await _postsCollection.doc(postId).update({
        'likes': FieldValue.increment(-1),
        'likedBy.$userId': FieldValue.delete(),
        'lastUpdated': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      logger.e('Error unliking post: $e');
    }
  }

  Future<Map<String, dynamic>> sendReminder(
    String fromUserId,
    String toUserId,
  ) async {
    try {
      final userDoc = await _firestore
          .collection('users')
          .doc(fromUserId)
          .get();
      final userName = userDoc.data()?['username'] ?? 'A friend';

      final projectId = 'packed42';

      // Use the new function name
      final url = Uri.parse(
        'https://us-central1-$projectId.cloudfunctions.net/sendMealReminderHTTP',
      );

      print('🌐 Calling Cloud Function: $url');

      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'targetUserId': toUserId,
          'reminderUserName': userName,
          'fromUserId': fromUserId,
        }),
      );

      print('📡 HTTP Response: ${response.statusCode}');
      print('📡 Response Body: ${response.body}');

      if (response.statusCode == 200) {
        final resultData = jsonDecode(response.body);
        print('✅ Reminder sent successfully: $resultData');
        return resultData;
      } else {
        throw Exception('HTTP ${response.statusCode}: ${response.body}');
      }
    } catch (e) {
      print('❌ HTTP Error sending reminder: $e');
      return await _sendReminderFallback(fromUserId, toUserId, e.toString());
    }
  }

  // Fallback method when Cloud Function fails
  Future<Map<String, dynamic>> _sendReminderFallback(
    String fromUserId,
    String toUserId,
    String error,
  ) async {
    try {
      final userDoc = await _firestore
          .collection('users')
          .doc(fromUserId)
          .get();
      final userName = userDoc.data()?['username'] ?? 'A friend';

      final now = DateTime.now();
      final ttlTime = now.add(Duration(days: 1));

      await _activitiesCollection.add({
        'type': 'reminder',
        'userId': fromUserId,
        'userName': userName,
        'targetUserId': toUserId,
        'content': '$userName reminded you to eat! 🍽️',
        'timestamp': FieldValue.serverTimestamp(),
        'read': false,
        '_ttl': ttlTime,
        'pushNotificationSent': false,
        'error': error,
      });

      return {
        'success': true,
        'message': 'Reminder created (fallback - no push notification)',
        'notificationSent': false,
        'hasFcmToken': false,
        'fallback': true,
        'error': error,
      };
    } catch (fallbackError) {
      return {
        'success': false,
        'error': 'Complete failure: $fallbackError',
        'message': 'Failed to send reminder',
      };
    }
  }

  // Add this method to help with FCM token management
  Future<void> saveFCMToken() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      String? token = await FirebaseMessaging.instance.getToken();
      if (token != null) {
        await _firestore.collection('users').doc(user.uid).update({
          'fcmToken': token,
          'fcmTokenUpdated': FieldValue.serverTimestamp(),
        });
        print('FCM token saved: $token');
      }
    } catch (e) {
      print('Error saving FCM token: $e');
    }
  }

  // Update user's last active timestamp
  Future<void> updateUserLastActive() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await _firestore.collection('users').doc(user.uid).update({
          'lastActive': FieldValue.serverTimestamp(),
        });
      }
    } catch (e) {
      logger.e('Error updating last active: $e');
    }
  }

  // Check if user is online (active in last 5 minutes)
  bool isUserOnline(Timestamp? lastActive) {
    if (lastActive == null) return false;

    final now = DateTime.now();
    final lastActiveTime = lastActive.toDate();
    final difference = now.difference(lastActiveTime);

    return difference.inMinutes < 5;
  }

  String getStatusText(Timestamp? lastActive, bool isOnline) {
    if (isOnline) return 'Online now';

    if (lastActive == null) return 'Never active';

    final now = DateTime.now();
    final lastActiveTime = lastActive.toDate();
    final difference = now.difference(lastActiveTime);

    if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h ago';
    } else {
      return '${difference.inDays}d ago';
    }
  }

  Stream<DocumentSnapshot> getUserStatusStream(String userId) {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(userId)
        .snapshots();
  }

  // Clean up old activities (can be called manually if needed)
  Future<void> cleanupOldActivities() async {
    try {
      final now = DateTime.now();
      final oneDayAgo = now.subtract(Duration(days: 1));

      final oldActivities = await _activitiesCollection
          .where('timestamp', isLessThan: Timestamp.fromDate(oneDayAgo))
          .get();

      final batch = _firestore.batch();
      for (final doc in oldActivities.docs) {
        batch.delete(doc.reference);
      }

      await batch.commit();
      logger.i('Cleaned up ${oldActivities.docs.length} old activities');
    } catch (e) {
      logger.e('Error cleaning up activities: $e');
    }
  }

  // Clean up old posts
  Future<void> cleanupOldPosts() async {
    try {
      final now = DateTime.now();
      final oneDayAgo = now.subtract(Duration(days: 1));

      final oldPosts = await _postsCollection
          .where('timestamp', isLessThan: Timestamp.fromDate(oneDayAgo))
          .get();

      final batch = _firestore.batch();
      for (final doc in oldPosts.docs) {
        batch.delete(doc.reference);
      }

      await batch.commit();
      logger.i('Cleaned up ${oldPosts.docs.length} old posts');
    } catch (e) {
      logger.e('Error cleaning up posts: $e');
    }
  }
}
