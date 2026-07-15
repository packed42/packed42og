// notifications.js
const functions = require("firebase-functions/v2");
const admin = require("./firebaseadmin"); // shared singleton – no double-init

/**
 * Send meal reminder push notification - HTTP VERSION
 */
exports.sendMealReminderHTTP = functions.https.onRequest(async (req, res) => {
  // Enable CORS for Flutter app
  res.set('Access-Control-Allow-Origin', '*');
  res.set('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
  res.set('Access-Control-Allow-Headers', 'Content-Type');

  // Handle preflight request
  if (req.method === 'OPTIONS') {
    res.status(204).send('');
    return;
  }

  console.log('🔔 sendMealReminderHTTP function called');

  try {
    const { targetUserId, reminderUserName, fromUserId } = req.body;

    if (!targetUserId || !reminderUserName) {
      res.status(400).json({
        success: false,
        error: "Missing required fields: targetUserId and reminderUserName"
      });
      return;
    }

    // Verify the target user exists and get their data
    const userDoc = await admin.firestore().collection("users").doc(targetUserId).get();
    
    if (!userDoc.exists) {
      res.status(404).json({
        success: false,
        error: "User not found with the provided ID"
      });
      return;
    }

    const userData = userDoc.data();
    const fcmToken = userData.fcmToken;
    const targetUserName = userData.username || 'User';

    console.log(`🎯 Target: ${targetUserName}, FCM token: ${fcmToken ? 'Present' : 'Missing'}`);

    let notificationSent = false;
    let notificationError = null;
    let notificationSkipped = false;
    let skipReason = '';

    // Check if user has meal reminders enabled
    const userSettings = await admin.firestore()
      .collection('user_settings')
      .doc(targetUserId)
      .get();

    const mealRemindersEnabled = userSettings.exists ? 
      (userSettings.data().meal_reminders !== false) : true; // Default to true if no settings

    console.log(`🔔 Meal reminders enabled for ${targetUserName}: ${mealRemindersEnabled}`);

    // Send push notification if token exists AND user has notifications enabled
    if (fcmToken && mealRemindersEnabled) {
      try {
        const message = {
          token: fcmToken,
          notification: {
            title: `Meal reminder from ${reminderUserName}`,
            body: "Don't forget to eat!",
            image: "https://your-app-url.com/notification-icon.png",
          },
          data: {
            type: "meal_reminder",
            fromUserName: reminderUserName,
            fromUserId: fromUserId || 'unknown',
            click_action: "FLUTTER_NOTIFICATION_CLICK",
            route: "/community",
          },
          android: {
            priority: "high",
            notification: {
              sound: "default",
              channelId: "meal_reminders",
              color: "#FF7834",
              icon: "notification_icon",
              image: "https://your-app-url.com/notification-image.png",
            },
          },
          apns: {
            payload: {
              aps: {
                sound: "default",
                badge: 1,
                category: "MEAL_REMINDER",
                mutableContent: 1,
              },
            },
          },
          webpush: {
            notification: {
              icon: "https://your-app-url.com/icon-192.png",
              badge: "https://your-app-url.com/badge-64.png",
              image: "https://your-app-url.com/notification-image.png",
              actions: [
                {
                  action: "view_community",
                  title: "👀 View Community",
                }
              ],
            },
          },
        };

        await admin.messaging().send(message);
        console.log('✅ Push notification sent successfully');
        notificationSent = true;
        
      } catch (notificationErr) {
        console.error("❌ Error sending push notification:", notificationErr);
        notificationError = notificationErr.message;
      }
    } else {
      if (!fcmToken) {
        skipReason = "No FCM token found";
        console.log("ℹ️ No FCM token found for user, skipping push notification");
      } else if (!mealRemindersEnabled) {
        skipReason = "Meal reminders disabled by user";
        console.log("ℹ️ Meal reminders disabled by user, skipping push notification");
      }
      notificationSkipped = true;
    }

    // Always create the activity
    const ttlTime = new Date(Date.now() + 24 * 60 * 60 * 1000); // 24 hours
    
    const activityData = {
      type: 'reminder',
      userId: fromUserId || 'system',
      userName: reminderUserName,
      targetUserId: targetUserId,
      targetUserName: targetUserName,
      content: `${reminderUserName} sent a meal reminder`,
      timestamp: admin.firestore.FieldValue.serverTimestamp(),
      read: false,
      pushNotificationSent: notificationSent,
      notificationSkipped: notificationSkipped,
      skipReason: skipReason,
      mealRemindersEnabled: mealRemindersEnabled,
      hasFcmToken: !!fcmToken,
      _ttl: ttlTime,
    };

    if (notificationError) {
      activityData.notificationError = notificationError;
    }

    const activityRef = await admin.firestore().collection('activities').add(activityData);
    console.log('✅ Activity created:', activityRef.id);

    res.json({ 
      success: true, 
      message: "Reminder processed successfully",
      notificationSent: notificationSent,
      notificationSkipped: notificationSkipped,
      skipReason: skipReason,
      hasFcmToken: !!fcmToken,
      mealRemindersEnabled: mealRemindersEnabled,
      activityId: activityRef.id,
      targetUserName: targetUserName,
    });
    
  } catch (error) {
    console.error("💥 Error in sendMealReminderHTTP:", error);
    res.status(500).json({
      success: false,
      error: error.message
    });
  }
});

/**
 * New function to handle different notification types
 */
exports.sendNotification = functions.https.onRequest(async (req, res) => {
  // Enable CORS
  res.set('Access-Control-Allow-Origin', '*');
  res.set('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
  res.set('Access-Control-Allow-Headers', 'Content-Type');

  if (req.method === 'OPTIONS') {
    res.status(204).send('');
    return;
  }

  console.log('🔔 sendNotification function called');

  try {
    const { userId, type, title, body, data } = req.body;

    if (!userId || !type || !title || !body) {
      res.status(400).json({
        success: false,
        error: "Missing required fields: userId, type, title, body"
      });
      return;
    }

    // Get user data and settings
    const [userDoc, settingsDoc] = await Promise.all([
      admin.firestore().collection("users").doc(userId).get(),
      admin.firestore().collection("user_settings").doc(userId).get()
    ]);

    if (!userDoc.exists) {
      res.status(404).json({
        success: false,
        error: "User not found"
      });
      return;
    }

    const userData = userDoc.data();
    const fcmToken = userData.fcmToken;
    const settings = settingsDoc.exists ? settingsDoc.data() : {};

    // Check if this notification type is enabled
    const notificationTypeEnabled = settings[`${type}_notifications`] !== false;

    if (!fcmToken || !notificationTypeEnabled) {
      res.json({
        success: true,
        notificationSent: false,
        reason: !fcmToken ? "No FCM token" : "Notifications disabled for this type"
      });
      return;
    }

    // Send notification
    const message = {
      token: fcmToken,
      notification: {
        title: title,
        body: body,
      },
      data: data || {},
      android: {
        priority: "high",
      },
    };

    await admin.messaging().send(message);
    
    console.log(`✅ ${type} notification sent successfully to user ${userId}`);

    res.json({
      success: true,
      notificationSent: true
    });

  } catch (error) {
    console.error("💥 Error in sendNotification:", error);
    res.status(500).json({
      success: false,
      error: error.message
    });
  }
});