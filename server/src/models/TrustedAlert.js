const mongoose = require('mongoose');

const schema = new mongoose.Schema(
  {
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    alertCode: { type: String, required: true, unique: true },
    status: { type: String, enum: ['active', 'cancelled', 'resolved'], default: 'active' },
    mode: { type: String, enum: ['sandbox', 'live'], default: 'sandbox' },
    shareLocation: { type: Boolean, default: false },
    locationAvailable: { type: Boolean, default: false }, // did the phone provide a GPS position at activation?
    // Legacy fields from Phase 3. No longer written: coordinates now live in SosLocation.
    latitude: { type: Number, default: null },
    longitude: { type: Number, default: null },
    accuracy: { type: Number, default: null },
    shareTokenHash: { type: String, index: true, sparse: true }, // the plain token is never stored
    shareExpiresAt: { type: Date, default: null },
    shareRevokedAt: { type: Date, default: null },
    cancelledAt: { type: Date, default: null },
    resolvedAt: { type: Date, default: null },
  },
  { timestamps: true }
);

schema.index({ userId: 1, createdAt: -1 });
// Duplicate protection enforced by the database: at most ONE active alert per user.
schema.index({ userId: 1 }, { unique: true, partialFilterExpression: { status: 'active' } });

module.exports = mongoose.model('TrustedAlert', schema);