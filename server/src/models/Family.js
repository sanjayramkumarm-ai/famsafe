const mongoose = require('mongoose');
const bcrypt = require('bcryptjs');
const crypto = require('crypto');
const { MAX_MEMBERS } = require('../config/env');

const memberInfoSchema = new mongoose.Schema(
  {
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    joinedAt: { type: Date, default: Date.now },
    // The member's own consent flag. Only the member can change it.
    shareLocation: { type: Boolean, default: false },
  },
  { _id: false }
);

const familySchema = new mongoose.Schema(
  {
    name: { type: String, required: true, trim: true, maxlength: 60 },
    // managerId is the family OWNER. Kept under this name so existing code keeps working.
    managerId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    memberIds: {
      type: [{ type: mongoose.Schema.Types.ObjectId, ref: 'User' }],
      validate: [(v) => v.length <= MAX_MEMBERS, `A family can have at most ${MAX_MEMBERS} members`],
    },
    adminIds: [{ type: mongoose.Schema.Types.ObjectId, ref: 'User' }],
    // Owner-chosen capacity (owner included). Old documents without it fall back to MAX_MEMBERS.
    maxMembers: { type: Number, default: Number(MAX_MEMBERS) || 10, min: 2, max: Number(MAX_MEMBERS) || 10 },
    // Permanent family code: HMAC hash for lookup, AES-256-GCM copy so members can see it.
    joinCodeHash: { type: String, index: { unique: true, sparse: true } },
    joinCodeEnc: { type: String },
    memberInfo: { type: [memberInfoSchema], default: [] },
    // Membership (set only by the verified payment flow, never by the app)
    plan: { type: String, enum: ['free', 'premium', 'premium_plus'], default: 'free' },
    planExpiresAt: { type: Date, default: null },
    planStartedAt: { type: Date, default: null },
    planAmount: { type: Number, default: 0 },
    // Admin controls (set only from the admin portal)
    capacityOverride: { type: Number, default: null, min: 1, max: 12 },
    membershipSuspended: { type: Boolean, default: false },
    suspendedAt: { type: Date, default: null },

    // Legacy single-code fields. No longer used (see models/Invitation.js). Kept so old documents load.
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

// Legacy helpers, kept for compatibility.
familySchema.methods.generateInvitation = function () {
  const code = crypto.randomBytes(4).toString('hex').toUpperCase();
  this.invitationCodeHash = bcrypt.hashSync(code, 8);
  this.invitationExpiresAt = new Date(Date.now() + 1000 * 60 * 60 * 24);
  return code;
};
familySchema.methods.checkInvitation = function (code) {
  if (!this.invitationCodeHash || !this.invitationExpiresAt) return false;
  if (Date.now() > this.invitationExpiresAt.getTime()) return false;
  return bcrypt.compareSync((code || '').trim().toUpperCase(), this.invitationCodeHash);
};

module.exports = mongoose.model('Family', familySchema);