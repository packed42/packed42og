// activityCleanup.js
const functions = require("firebase-functions/v2");
const admin = require("./firebaseadmin");

/**
 * Clean up activities older than 1 day (runs every 6 hours)
 */
const cleanupOldActivities = functions.scheduler
  .onSchedule(
    {
      schedule: "0 */6 * * *", // Every 6 hours
      timeZone: "UTC",
    },
    async () => {
      try {
        const now = new Date();
        const oneDayAgo = new Date(now.getTime() - (24 * 60 * 60 * 1000)); // 24 hours ago
        
        console.log(`Cleaning up activities older than: ${oneDayAgo}`);
        
        // Query activities older than 1 day
        const oldActivities = await admin
          .firestore()
          .collection("activities")
          .where("timestamp", "<=", oneDayAgo)
          .get();

        const batch = admin.firestore().batch();
        let deletedCount = 0;

        oldActivities.forEach((doc) => {
          batch.delete(doc.ref);
          deletedCount++;
        });

        // Also clean up reactions for these activities
        const activityIds = oldActivities.docs.map(doc => doc.id);
        
        for (const activityId of activityIds) {
          const reactionsSnapshot = await admin
            .firestore()
            .collection("activities")
            .doc(activityId)
            .collection("reactions")
            .get();
          
          reactionsSnapshot.forEach((reactionDoc) => {
            batch.delete(reactionDoc.ref);
          });
          
          console.log(`Cleaned up ${reactionsSnapshot.size} reactions for activity ${activityId}`);
        }

        await batch.commit();
        
        console.log(`Successfully cleaned up ${deletedCount} activities and their reactions`);
        return { deletedCount, timestamp: now };
      } catch (error) {
        console.error("Error cleaning up old activities:", error);
        throw new Error(`Failed to clean up activities: ${error.message}`);
      }
    }
  );

/**
 * Alternative: Cleanup on activity creation (prevents too many old activities)
 */
const enforceActivityTTL = functions.firestore
  .onDocumentCreated("activities/{activityId}", async (event) => {
    try {
      const activityData = event.data.data();
      const activityTimestamp = activityData.timestamp;
      
      if (!activityTimestamp) {
        console.log("Activity missing timestamp, setting TTL");
        // Set a TTL field for automatic deletion
        await event.data.ref.set({
          _ttl: new Date(Date.now() + 24 * 60 * 60 * 1000), // 24 hours from now
        }, { merge: true });
      }
      
      return null;
    } catch (error) {
      console.error("Error setting activity TTL:", error);
      return null;
    }
  });

module.exports = {
  cleanupOldActivities,
  enforceActivityTTL
};