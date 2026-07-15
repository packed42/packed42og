const functions = require("firebase-functions");
const admin = require("firebase-admin");
admin.initializeApp();

/**
 * Generate a random code of specified length
 * @param {number} length - The length of the code to generate
 * @return {string} The generated random code
 */
function generateRandomCode(length) {
  const chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
  let result = "";
  for (let i = 0; i < length; i++) {
    result += chars.charAt(Math.floor(Math.random() * chars.length));
  }
  return result;
}

/**
 * Generate an invite code for the authenticated user
 * @return {Object} Object containing the generated code
 */
exports.generateInviteCode = functions.https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated",
    );
  }

  const userId = context.auth.uid;
  const code = generateRandomCode(8);

  try {
    await admin.firestore().collection("invites").doc(code).set({
      createdBy: userId,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
      used: false,
      expiresAt: new Date(Date.now() + 7 * 24 * 60 * 60 * 1000),
    });

    return {code};
  } catch (error) {
    console.error("Error generating invite code:", error);
    throw new functions.https.HttpsError(
        "internal",
        "Unable to generate invite code",
    );
  }
});

/**
 * Process an invite code and create friend relationship
 * @param {Object} data - The request data containing the code
 * @param {string} data.code - The invite code to process
 * @return {Object} Object containing success status and inviter ID
 */
exports.processInviteCode = functions.https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated",
    );
  }

  const {code} = data;
  const newUserId = context.auth.uid;

  if (!code) {
    throw new functions.https.HttpsError(
        "invalid-argument",
        "Invite code is required",
    );
  }

  try {
    const inviteRef = admin.firestore().collection("invites").doc(code);
    const inviteDoc = await inviteRef.get();

    if (!inviteDoc.exists) {
      throw new functions.https.HttpsError("not-found", "Invalid invite code");
    }

    const inviteData = inviteDoc.data();

    if (inviteData.used) {
      throw new functions.https.HttpsError(
          "failed-precondition",
          "Invite code already used",
      );
    }

    if (inviteData.expiresAt && inviteData.expiresAt.toDate() < new Date()) {
      throw new functions.https.HttpsError(
          "failed-precondition",
          "Invite code expired",
      );
    }

    await inviteRef.update({
      used: true,
      usedBy: newUserId,
      usedAt: admin.firestore.FieldValue.serverTimestamp(),
    });

    const inviterId = inviteData.createdBy;

    const [inviterDoc, newUserDoc] = await Promise.all([
      admin.firestore().collection("users").doc(inviterId).get(),
      admin.firestore().collection("users").doc(newUserId).get(),
    ]);

    const inviterName = inviterDoc.exists ?
      (inviterDoc.data().username || "User") :
      "User";
    const newUserName = newUserDoc.exists ?
      (newUserDoc.data().username || "User") :
      "User";

    await Promise.all([
      admin.firestore()
          .collection("users")
          .doc(inviterId)
          .collection("friends")
          .doc(newUserId)
          .set({
            addedAt: admin.firestore.FieldValue.serverTimestamp(),
            username: newUserName,
            isMember: true,
          }),
      admin.firestore()
          .collection("users")
          .doc(newUserId)
          .collection("friends")
          .doc(inviterId)
          .set({
            addedAt: admin.firestore.FieldValue.serverTimestamp(),
            username: inviterName,
            isMember: true,
          }),
    ]);

    return {success: true, inviterId};
  } catch (error) {
    console.error("Error processing invite code:", error);
    throw new functions.https.HttpsError(
        "internal",
        "Unable to process invite code",
    );
  }
});
