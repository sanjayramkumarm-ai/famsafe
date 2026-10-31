const mongoose = require('mongoose');

const schema = new mongoose.Schema(
  {
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    alertCode: { type: String, required: true, unique: true },
    status: { type: String, enum: ['active', 'cancelled'], default: 'active' },
    mode: { type: String, enum: ['sandbox', 'live'], default: 'sandbox' },
    shareLocation: { type: Boolean, default: false },
    // Coordinates are stored only when the user consented to location sharing.
    latitude: { type: Number, default: null },
    longitude: { type: Number, default: null },
    accuracy: { type: Number, default: null },
    shareTokenHash: { type: String, index: true, sparse: true }, // the plain token is never stored
    shareExpiresAt: { type: Date, default: null },
    shareRevokedAt: { type: Date, default: null },
    cancelledAt: { type: Date, default: null },
  },
  { timestamps: true }
);

schema.index({ userId: 1, createdAt: -1 });

module.exports = mongoose.model('TrustedAlert', schema);