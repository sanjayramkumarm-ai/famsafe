const mongoose = require('mongoose');

// One row per trusted contact following a journey. Only a keyed hash of that contact's link token is stored.
const schema = new mongoose.Schema(
  {
    journeyId: { type: mongoose.Schema.Types.ObjectId, ref: 'Journey', required: true },
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    contactId: { type: mongoose.Schema.Types.ObjectId, ref: 'TrustedContact', required: true },
    contactName: { type: String, default: '' }, // snapshot, so history still reads after a contact is deleted
    tokenHash: { type: String, unique: true, sparse: true },
    sharingStatus: { type: String, enum: ['active', 'revoked', 'ended'], default: 'active' },
  },
  { timestamps: true }
);
schema.index({ journeyId: 1, contactId: 1 }, { unique: true });

module.exports = mongoose.model('JourneyContact', schema);