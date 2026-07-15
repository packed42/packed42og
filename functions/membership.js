// membership.js
const { onDocumentCreated } = require("firebase-functions/v2/firestore");
const { onCall } = require("firebase-functions/v2/https");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore, FieldValue, Timestamp } = require("firebase-admin/firestore");

// Initialize Admin SDK once
initializeApp();
const db = getFirestore();

/**
 * Trigger: New member created
 */
exports.onMemberCreate = onDocumentCreated("members/{memberId}", async (event) => {
  const snap = event.data;
  if (!snap) return;
  const newData = snap.data();
  console.log("New member:", newData);
  return null;
});

/**
 * Trigger: Update membership when an order is created
 */
exports.updateMembershipOnOrder = onDocumentCreated("users/{userId}/orders/{orderId}", async (event) => {
  const snap = event.data;
  const { userId } = event.params;

  try {
    if (!snap) return;
    const orderData = snap.data();

    // Check if order has a valid date
    if (!orderData.date) {
      console.log("Order missing date field, skipping membership update");
      return null;
    }

    let orderDate;
    if (orderData.date instanceof Timestamp) {
      orderDate = orderData.date.toDate();
    } else if (typeof orderData.date === "string") {
      orderDate = new Date(orderData.date);
    } else {
      console.log("Invalid date format, skipping membership update");
      return null;
    }

    const currentDate = new Date();

    // Only count orders from this month
    if (
      orderDate.getMonth() === currentDate.getMonth() &&
      orderDate.getFullYear() === currentDate.getFullYear()
    ) {
      const membershipsRef = db.collection("memberships");
      const membershipDoc = await membershipsRef.doc(userId).get();

      if (!membershipDoc.exists) {
        console.log(`No membership document found for user: ${userId}`);
        return null;
      }

      const membershipData = membershipDoc.data();
      const currentOrders = membershipData.ordersThisMonth || 0;
      const newOrdersCount = currentOrders + 1;
      const orderTarget = membershipData.orderTarget || 20;

      const updates = {
        ordersThisMonth: newOrdersCount,
        updatedAt: FieldValue.serverTimestamp(),
      };

      // Upgrade to premium if target reached
      if (newOrdersCount >= orderTarget && membershipData.tier !== "premium") {
        updates.tier = "premium";

        await db.collection("users").doc(userId).update({
          hasPremium: true,
          premiumSince: FieldValue.serverTimestamp(),
        });

        console.log(`User ${userId} upgraded to premium membership`);
      }

      await membershipsRef.doc(userId).update(updates);
      console.log(`Updated order count for user ${userId}: ${newOrdersCount}`);
    }

    return null;
  } catch (error) {
    console.error("Error updating membership status:", error);
    throw new Error("Failed to update membership status");
  }
});

/**
 * Callable: Force membership update manually
 */
exports.forceMembershipUpdate = onCall(async (request) => {
  const context = request.auth;
  if (!context) {
    throw new Error("You must be authenticated to use this function");
  }

  const userId = context.uid;

  try {
    // First day of current month
    const firstDayOfMonth = new Date();
    firstDayOfMonth.setDate(1);
    firstDayOfMonth.setHours(0, 0, 0, 0);

    // Count orders this month
    const ordersSnapshot = await db
      .collection("users")
      .doc(userId)
      .collection("orders")
      .where("date", ">=", firstDayOfMonth.toISOString())
      .get();

    const ordersThisMonth = ordersSnapshot.size;

    const membershipsRef = db.collection("memberships");
    let membershipDoc = await membershipsRef.doc(userId).get();

    if (!membershipDoc.exists) {
      // Create membership doc if missing
      const userDoc = await db.collection("users").doc(userId).get();
      const userData = userDoc.data() || {};

      await membershipsRef.doc(userId).set({
        userId: userId,
        username: userData.username || "",
        tier: "standard",
        ordersThisMonth: ordersThisMonth,
        orderTarget: 20,
        createdAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      });

      membershipDoc = await membershipsRef.doc(userId).get();
    }

    const membershipData = membershipDoc.data();
    const orderTarget = membershipData.orderTarget || 20;

    // Determine new tier
    const newTier = ordersThisMonth >= orderTarget ? "premium" : "standard";

    // Update membership doc
    await membershipsRef.doc(userId).update({
      ordersThisMonth: ordersThisMonth,
      tier: newTier,
      updatedAt: FieldValue.serverTimestamp(),
    });

    // Update user doc if upgraded
    if (newTier === "premium" && membershipData.tier !== "premium") {
      await db.collection("users").doc(userId).update({
        hasPremium: true,
        premiumSince: FieldValue.serverTimestamp(),
      });
    }

    return {
      success: true,
      ordersThisMonth,
      tier: newTier,
      message: "Membership status updated successfully",
    };
  } catch (error) {
    console.error("Error in forceMembershipUpdate:", error);
    throw new Error("Failed to update membership status");
  }
});
