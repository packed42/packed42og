const functions = require("firebase-functions/v2"); // Use v2 SDK
const admin = require("./firebaseadmin"); // Use shared admin

// Helper: Generate a random alphanumeric code
function generateRandomCode(length) {
  const chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
  let result = "";
  for (let i = 0; i < length; i++) {
    result += chars.charAt(Math.floor(Math.random() * chars.length));
  }
  return result;
}

/**
 * Generate invite link for authenticated user
 */
const generateInviteLink = functions.https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "Authentication required");
  }

  try {
    const code = generateRandomCode(12);
    const userId = context.auth.uid;

    await admin.firestore().collection("invites").doc(code).set({
      createdBy: userId,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
      used: false,
      expiresAt: new Date(Date.now() + 7 * 24 * 60 * 60 * 1000), // 7 days expiration
    });

    return {
      code,
      link: `https://packed42.page.link/invite?code=${code}`,
    };
  } catch (error) {
    console.error("Error generating invite link:", error);
    throw new functions.https.HttpsError("internal", "Failed to generate invite link");
  }
});

/**
 * Process invite code and create friend relationship
 */
const processInvite = functions.https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "Authentication required");
  }

  const { code } = data;
  if (!code) {
    throw new functions.https.HttpsError("invalid-argument", "Invite code is required");
  }

  try {
    const inviteRef = admin.firestore().collection("invites").doc(code);
    const inviteDoc = await inviteRef.get();

    if (!inviteDoc.exists) {
      throw new functions.https.HttpsError("not-found", "Invalid invite code");
    }

    const inviteData = inviteDoc.data();

    if (inviteData.used) {
      throw new functions.https.HttpsError("failed-precondition", "Invite code already used");
    }

    if (inviteData.expiresAt.toDate() < new Date()) {
      throw new functions.https.HttpsError("failed-precondition", "Invite code expired");
    }

    const inviterId = inviteData.createdBy;
    const newUserId = context.auth.uid;

    // Check if already friends
    const existingFriendDoc = await admin
      .firestore()
      .collection("users")
      .doc(inviterId)
      .collection("friends")
      .doc(newUserId)
      .get();

    if (existingFriendDoc.exists) {
      throw new functions.https.HttpsError("failed-precondition", "Users are already friends");
    }

    // Get both user profiles
    const [inviterDoc, newUserDoc] = await Promise.all([
      admin.firestore().collection("users").doc(inviterId).get(),
      admin.firestore().collection("users").doc(newUserId).get(),
    ]);

    if (!inviterDoc.exists || !newUserDoc.exists) {
      throw new functions.https.HttpsError("not-found", "One or both users not found");
    }

    const inviterData = inviterDoc.data();
    const newUserData = newUserDoc.data();

    // Mark invite as used
    await inviteRef.update({
      used: true,
      usedBy: newUserId,
      usedAt: admin.firestore.FieldValue.serverTimestamp(),
    });

    // Create mutual friend relationships
    const batch = admin.firestore().batch();

    batch.set(
      admin.firestore().collection("users").doc(inviterId).collection("friends").doc(newUserId),
      {
        uid: newUserId,
        username: newUserData.usernameDisplay || newUserData.username,
        addedAt: admin.firestore.FieldValue.serverTimestamp(),
        isMember: true,
        status: "active",
      }
    );

    batch.set(
      admin.firestore().collection("users").doc(newUserId).collection("friends").doc(inviterId),
      {
        uid: inviterId,
        username: inviterData.usernameDisplay || inviterData.username,
        addedAt: admin.firestore.FieldValue.serverTimestamp(),
        isMember: true,
        status: "active",
      }
    );

    await batch.commit();

    // Notify inviter
    await sendFriendNotification(inviterId, newUserData.usernameDisplay || newUserData.username);

    return {
      success: true,
      friend: {
        uid: inviterId,
        username: inviterData.usernameDisplay || inviterData.username,
      },
    };
  } catch (error) {
    console.error("Error processing invite:", error);
    throw new functions.https.HttpsError("internal", `Failed to process invite: ${error.message}`);
  }
});

/**
 * Send push notification when friend is added
 */
async function sendFriendNotification(userId, friendName) {
  try {
    const userDoc = await admin.firestore().collection("users").doc(userId).get();
    const fcmToken = userDoc.data()?.fcmToken;

    if (fcmToken) {
      const message = {
        token: fcmToken,
        notification: {
          title: "New Friend Added!",
          body: `${friendName} accepted your invite and is now your friend!`,
        },
        data: {
          type: "friend_added",
          friendId: userId,
          click_action: "FLUTTER_NOTIFICATION_CLICK",
        },
      };

      await admin.messaging().send(message);
    }
  } catch (error) {
    console.error("Error sending notification:", error);
  }
}

/**
 * Clean up expired invites daily
 */
const cleanupExpiredInvites = functions.scheduler
  .onSchedule(
    {
      schedule: "every 24 hours",
      timeZone: "UTC",
    },
    async () => {
      try {
        const now = new Date();
        const expiredInvites = await admin
          .firestore()
          .collection("invites")
          .where("expiresAt", "<=", now)
          .where("used", "==", false)
          .get();

        const batch = admin.firestore().batch();
        expiredInvites.forEach((doc) => batch.delete(doc.ref));

        await batch.commit();
        console.log(`Cleaned up ${expiredInvites.size} expired invites`);
        return null;
      } catch (error) {
        console.error("Error cleaning up expired invites:", error);
        throw new Error(`Failed to clean up expired invites: ${error.message}`);
      }
    }
  );

// Export functions so index.js can use them
module.exports = {
  generateInviteLink,
  processInvite,
  cleanupExpiredInvites,
};