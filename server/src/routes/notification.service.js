const Notification = require('../models/Notification');
const User = require('../models/User');

// Creates in-app notification rows. Push delivery (FCM) is a separate, explicitly
// configured integration — do NOT mark "delivered" until the provider confirms.
async function createNotifications(recipientIds, type, title, message, relatedEntityId = null) {
  if (!recipientIds.length) return [];
  return Notification.insertMany(
    recipientIds.map((recipientId) => ({ recipientId, type, title, message, relatedEntityId }))
  );
}

async function sendPush(userIds, title, body) {
  // UNCONFIGURED INTEGRATION — requires FAMSAFE_FCM_SERVER_KEY + device tokens.
  // Integrate firebase-admin here; only then update deliveryReceipts.deliveredAt.
  console.warn('[FCM] Push not configured — in-app notifications only.');
  return { sent: 0, configured: false };
}

module.exports = { createNotifications, sendPush };
