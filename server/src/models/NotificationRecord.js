const mongoose = require('mongoose');

// One row per delivery attempt. "delivered" is only ever set from a provider-signed callback.
const schema = new mongoose.Schema(
  {
    alertId: { type: mongoose.Schema.Types.ObjectId, ref: 'TrustedAlert', required: true },
    contactId: { type: mongoose.Schema.Types.ObjectId, ref: 'TrustedContact', required: true }, // recipient reference
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    channel: { type: String, enum: ['sms', 'push', 'in_app'], required: true },
    kind: { type: String, enum: ['alert', 'cancel'], default: 'alert' },
    status: {
      type: String,
      enum: ['queued', 'sandbox', 'sent', 'delivered', 'failed', 'not_configured'],
      default: 'queued',
    },
    attemptedAt: { type: Date, default: Date.now },
    providerRef: { type: String, default: null }, // e.g. Twilio message SID
    errorCode: { type: String, default: null },
  },
  { timestamps: true }
);

schema.index({ alertId: 1 });
schema.index({ providerRef: 1 }, { sparse: true });

module.exports = mongoose.model('NotificationRecord', schema);