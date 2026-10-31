const mongoose = require('mongoose');
const crypto = require('crypto');
const { JWT_SECRET } = require('../config/env');

// No 0/O/1/I/L so codes are easy to read aloud. 32 chars ^ 10 = 50 bits.
const ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

const invitationSchema = new mongoose.Schema(
  {
    familyId: { type: mongoose.Schema.Types.ObjectId, ref: 'Family', required: true },
    codeHash: { type: String, required: true, unique: true }, // HMAC-SHA256, never the plain code
    codeHint: { type: String, default: '' },                  // last 2 chars, for the owner's list
    createdBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    expiresAt: { type: Date, required: true },
    maxUses: { type: Number, default: 5, min: 1, max: 20 },
    usedCount: { type: Number, default: 0, min: 0 },
    usedBy: [{ type: mongoose.Schema.Types.ObjectId, ref: 'User' }],
    revokedAt: { type: Date, default: null },
  },
  { timestamps: true }
);

invitationSchema.index({ familyId: 1, revokedAt: 1, expiresAt: 1 });
// Mongo removes invitation records 30 days after they expire.
invitationSchema.index({ expiresAt: 1 }, { expireAfterSeconds: 60 * 60 * 24 * 30 });

invitationSchema.statics.generateCode = function () {
  let out = '';
  for (let i = 0; i < 10; i++) out += ALPHABET[crypto.randomInt(ALPHABET.length)];
  return out;
};
invitationSchema.statics.normalize = function (raw) {
  return String(raw || '').toUpperCase().replace(/[^A-Z0-9]/g, '');
};
invitationSchema.statics.hashCode = function (code) {
  return crypto.createHmac('sha256', String(JWT_SECRET)).update(String(code)).digest('hex');
};

module.exports = mongoose.model('Invitation', invitationSchema);