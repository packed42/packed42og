// Shared admin SDK
const admin = require("./firebaseadmin"); // initializeApp already called there

// Import invite functions
const { generateInviteLink, processInvite, cleanupExpiredInvites } = require("./invites");

// Import auto-logger function
const { logNutritionOnDelivery } = require("./autologger");

// Import membership functions (v2 modular style)
const { resetMonthlyOrders, updateMembershipOnOrder, forceMembershipUpdate } = require("./membership");

// Import notification functions (v2 style)
const notifications = require('./notifications');

// Import cleaner functions
const { cleanupOldActivities } = require('./activityCleanup');

// Import friend code functions
// Add your friend code functions here when ready

// Export invite functions
exports.generateInviteLink = generateInviteLink;
exports.processInvite = processInvite;
exports.cleanupExpiredInvites = cleanupExpiredInvites;

// Export auto-logger function
exports.logNutritionOnDelivery = logNutritionOnDelivery;

// Export membership functions
exports.resetMonthlyOrders = resetMonthlyOrders;
exports.updateMembershipOnOrder = updateMembershipOnOrder;
exports.forceMembershipUpdate = forceMembershipUpdate;

// Export notification functions
exports.sendMealReminderHTTP = notifications.sendMealReminderHTTP;
exports.sendNotification = notifications.sendNotification;

// Export cleaner functions
exports.cleanupOldActivities = cleanupOldActivities;

// Export friend code functions
// Add your friend code functions here when ready