const mongoose = require('mongoose');

// The raw session token only lives in the admin's cookie. We store its SHA-256 hash.
const schema = new mongoose.Schema({
  adminId: { type: mongoose.Schema.Types.ObjectId, ref: 'AdminUser', required: true, index: true },
  tokenHash: { type: String, required: true, unique: true },
  remember: { type: Boolean, default: false },
  createdAt: { type: Date, default: Date.now },
  lastSeenAt: { type: Date, default: Date.now },
  expiresAt: { type: Date, required: true },
  ip: { type: String, default: '' },
  userAgent: { type: String, default: '' },
  revokedAt: { type: Date, default: null },
});
schema.index({ expiresAt: 1 }, { expireAfterSeconds: 0 }); // Mongo removes expired sessions

module.exports = mongoose.model('AdminSession', schema);