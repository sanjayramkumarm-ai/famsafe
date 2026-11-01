const mongoose = require('mongoose');

// One row per delivery attempt. "delivered" is only ever set from a provider-signed callback.
const schema = new mongoose.Schema(
  {
    journeyId: { type: mongoose.Schema.Types.ObjectId, ref: 'Journey', required: true },
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    contactId: { type: mongoose.Schema.Types.ObjectId, ref: 'TrustedContact', required: true },
    notificationType: {
      type: String,
      enum: ['journey_started', 'journey_ended', 'journey_cancelled', 'overdue', 'checked_in_safe', 'journey_extended'],
      required: true,
    },
    channel: { type: String, enum: ['sms'], default: 'sms' },
    deliveryStatus: {
      type: String,
      enum: ['queued', 'sandbox', 'sent', 'delivered', 'failed', 'not_configured'],
      default: 'queued',
    },
    providerRef: { type: String, default: null },
    errorCode: { type: String, default: null },
  },
  { timestamps: true }
);
schema.index({ journeyId: 1 });
schema.index({ providerRef: 1 }, { sparse: true });

module.exports = mongoose.model('JourneyNotification', schema);