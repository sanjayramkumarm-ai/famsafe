const mongoose = require('mongoose');

// Append-only audit trail. Never stores coordinates or phone numbers.
const schema = new mongoose.Schema(
  {
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    alertId: { type: mongoose.Schema.Types.ObjectId, ref: 'TrustedAlert', default: null },
    action: { type: String, required: true },
    meta: { type: mongoose.Schema.Types.Mixed, default: {} },
    at: { type: Date, default: Date.now },
  },
  { versionKey: false }
);
schema.index({ alertId: 1, at: 1 });
schema.index({ userId: 1, at: -1 });

module.exports = mongoose.model('SosAudit', schema);