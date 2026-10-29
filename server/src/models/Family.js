const mongoose = require('mongoose');
const bcrypt = require('bcryptjs');
const crypto = require('crypto');
const { MAX_MEMBERS } = require('../config/env');

const familySchema = new mongoose.Schema(
  {
    name: { type: String, required: true, trim: true, maxlength: 60 },
    managerId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    memberIds: {
      type: [{ type: mongoose.Schema.Types.ObjectId, ref: 'User' }],
      validate: [(v) => v.length <= MAX_MEMBERS, `A family can have at most ${MAX_MEMBERS} members`],
    },
    invitationCodeHash: { type: String, default: null },
    invitationExpiresAt: { type: Date, default: null },
    settings: {
      allowMemberInvites: { type: Boolean, default: true },
      checkInReminderMinutes: { type: Number, default: 60 },
    },
  },
  { timestamps: true }
);

familySchema.index({ managerId: 1 });
familySchema.index({ memberIds: 1 });

// Generate a 6-char invite code, store only its hash. Returns plain code ONCE.
familySchema.methods.generateInvitation = function () {
  const code = crypto.randomBytes(4).toString('hex').toUpperCase(); // 8 chars
  this.invitationCodeHash = bcrypt.hashSync(code, 8);
  this.invitationExpiresAt = new Date(Date.now() + 1000 * 60 * 60 * 24); // 24h
  return code;
};
familySchema.methods.checkInvitation = function (code) {
  if (!this.invitationCodeHash || !this.invitationExpiresAt) return false;
  if (Date.now() > this.invitationExpiresAt.getTime()) return false; // expired
  return bcrypt.compareSync((code || '').trim().toUpperCase(), this.invitationCodeHash);
};

module.exports = mongoose.model('Family', familySchema);
