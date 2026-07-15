const functions = require("firebase-functions/v2");
const admin = require("./firebaseadmin"); // shared admin init

// Helper functions (same as before)
function calculateNutritionFromOrder(orderItems) {
  let totalCalories = 0, totalProtein = 0, totalCarbs = 0, totalFats = 0;

  orderItems.forEach((item) => {
    totalCalories += item.calories || 0;
    totalProtein += item.protein || 0;
    totalCarbs += item.carbs || 0;
    totalFats += item.fats || 0;
  });

  return {
    calories: Math.round(totalCalories),
    protein: Math.round(totalProtein),
    carbs: Math.round(totalCarbs),
    fats: Math.round(totalFats),
  };
}

function getMealTypeFromTime(deliveryTime) {
  const hour = deliveryTime.getHours();
  if (hour >= 6 && hour < 11) return "Breakfast";
  if (hour >= 11 && hour < 17) return "Lunch";
  return "Dinner";
}

function formatDateToYYYYMMDD(date) {
  const d = new Date(date);
  const year = d.getFullYear();
  const month = String(d.getMonth() + 1).padStart(2, "0");
  const day = String(d.getDate()).padStart(2, "0");
  return `${year}-${month}-${day}`;
}

async function updateNutritionLog(userId, date, mealType, nutritionData, orderItems, orderId) {
  const dateStr = formatDateToYYYYMMDD(date);
  const usersCollection = admin.firestore().collection("users");
  const nutritionRef = usersCollection.doc(userId).collection("nutritionLog").doc(dateStr);

  const userDoc = await usersCollection.doc(userId).get();
  if (!userDoc.exists) {
    console.error(`User ${userId} not found`);
    return;
  }

  const userData = userDoc.data();
  const mealItems = orderItems.map((item) => ({
    name: item.title,
    calories: item.calories,
    protein: item.protein,
    carbs: item.carbs,
    fats: item.fats,
    timestamp: admin.firestore.FieldValue.serverTimestamp(),
    type: "auto",
    orderId: orderId,
    quantity: item.quantity,
    unitCalories: item.unitCalories,
    unitProtein: item.unitProtein,
    unitCarbs: item.unitCarbs,
    unitFats: item.unitFats,
  }));

  await admin.firestore().runTransaction(async (transaction) => {
    const doc = await transaction.get(nutritionRef);
    const currentData = doc.exists ? doc.data() : {};

    const currentMealItems = currentData.mealItems || {};
    const existingItems = currentMealItems[mealType] || [];
    const updatedItems = [...existingItems, ...mealItems];

    const currentMeals = currentData.meals || {};
    const currentMeal = currentMeals[mealType] || { calories: 0, protein: 0, carbs: 0, fats: 0 };
    const updatedMeal = {
      calories: (currentMeal.calories || 0) + nutritionData.calories,
      protein: (currentMeal.protein || 0) + nutritionData.protein,
      carbs: (currentMeal.carbs || 0) + nutritionData.carbs,
      fats: (currentMeal.fats || 0) + nutritionData.fats,
    };

    const baseTotals = {
      calories: currentData.caloriesConsumed || 0,
      protein: currentData.proteinConsumed || 0,
      carbs: currentData.carbsConsumed || 0,
      fats: currentData.fatsConsumed || 0,
    };

    const updatedTotals = {
      caloriesConsumed: baseTotals.calories + nutritionData.calories,
      proteinConsumed: baseTotals.protein + nutritionData.protein,
      carbsConsumed: baseTotals.carbs + nutritionData.carbs,
      fatsConsumed: baseTotals.fats + nutritionData.fats,
    };

    const updatedData = {
      ...updatedTotals,
      meals: { ...currentMeals, [mealType]: updatedMeal },
      mealItems: { ...currentMealItems, [mealType]: updatedItems },
      date: dateStr,
      lastUpdated: admin.firestore.FieldValue.serverTimestamp(),
      userId,
      username: userData.usernameDisplay || userData.username || "Unknown",
    };

    if (doc.exists) transaction.update(nutritionRef, updatedData);
    else transaction.set(nutritionRef, updatedData);
  });
}

/**
 * Trigger: On order document update, log nutrition when delivered
 */
exports.logNutritionOnDelivery = functions.firestore
  .onDocumentUpdated("orders/{orderId}", async (event) => {
    const before = event.data.before;
    const after = event.data.after;
    const orderId = event.params.orderId;

    if (!before || !after) return null;

    const beforeData = before.data();
    const afterData = after.data();

    if (beforeData.status !== "delivered" && afterData.status === "delivered") {
      try {
        const userId = afterData.userId;
        const orderItems = afterData.items || [];
        const deliveryDate = new Date(afterData.deliveryTimestamp || admin.firestore.Timestamp.now().toDate());
        const mealType = afterData.mealType || getMealTypeFromTime(deliveryDate);

        const nutritionData = calculateNutritionFromOrder(orderItems);

        await updateNutritionLog(userId, deliveryDate, mealType, nutritionData, orderItems, orderId);

        console.log(`Nutrition logged for order ${orderId} for user ${userId}`);
      } catch (error) {
        console.error("Error logging nutrition:", error);
      }
    }

    return null;
  });
