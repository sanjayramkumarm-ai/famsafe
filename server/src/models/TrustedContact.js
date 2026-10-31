const mongoose = require('mongoose');
const { encrypt, decrypt, hmac } = require('../utils/fieldCrypto');

const RELATIONSHIPS = ['Mother', 'Father', 'Brother', 'Sister', 'Friend', 'Spouse', 'Other'];

const trustedContactSchema = new mongoose.Schema(
  {
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    contactName: { type: String, required: true, trim: true, minlength: 2, maxlength: 60 },
    relationship: { type: String, enum: RELATIONSHIPS, required: true },
    // The phone number is encrypted at rest. phoneHash is a keyed hash used only for duplicate detection.
    phoneEnc: { type: String, required: true },
    phoneHash: { type: String, required: true },
    phoneLast4: { type: String, default: '' },
    phoneCountry: { type: String, default: 'IN' },
    email: { type: String, default: '', trim: true, lowercase: true, maxlength: 120 },
    verificationStatus: { type: String, enum: ['unverified', 'pending', 'verified'], default: 'unverified' },
    verifiedAt: { type: Date, default: null },
    emergencyPriority: {
      type: Number, min: 1, max: 5, default: 1,
      validate: { validator: Number.isInteger, message: 'Priority must be a whole number' },
    },
    receiveSosAlerts: { type: Boolean, default: true },
    // OTP bookkeeping only. The code itself lives with the provider.
    otpSentAt: Date,
    otpExpiresAt: Date,
    otpWindowStart: Date,
    otpSendCount: { type: Number, default: 0 },
    otpAttempts: { type: Number, default: 0 },
  },
  { timestamps: true }
);

trustedContactSchema.index({ userId: 1, phoneHash: 1 }, { unique: true });
trustedContactSchema.index({ userId: 1, emergencyPriority: 1 });

trustedContactSchema.statics.RELATIONSHIPS = RELATIONSHIPS;
trustedContactSchema.statics.hashPhone = (e164) => hmac('phone:' + e164);

trustedContactSchema.methods.setPhone = function (e164, country) {
  this.phoneEnc = encrypt(e164);
  this.phoneHash = hmac('phone:' + e164);
  this.phoneLast4 = e164.slice(-4);
  this.phoneCountry = country || 'IN';
};
trustedContactSchema.methods.getPhone = function () { return decrypt(this.phoneEnc); };

trustedContactSchema.methods.resetVerification = function () {
  this.verificationStatus = 'unverified';
  this.verifiedAt = null;
  this.otpSentAt = undefined;
  this.otpExpiresAt = undefined;
  this.otpWindowStart = undefined;
  this.otpSendCount = 0;
  this.otpAttempts = 0;
};

trustedContactSchema.methods.toApi = function (detail = false) {
  const p = this.getPhone();
  const out = {
    id: String(this._id),
    contactName: this.contactName,
    relationship: this.relationship,
    phoneMasked: p.slice(0, 3) + '\u2022'.repeat(Math.max(0, p.length - 7)) + p.slice(-4),
    phoneCountry: this.phoneCountry,
    email: this.email || '',
    verificationStatus: this.verificationStatus,
    verifiedAt: this.verifiedAt,
    emergencyPriority: this.emergencyPriority,
    receiveSosAlerts: this.receiveSosAlerts,
    createdAt: this.createdAt,
    updatedAt: this.updatedAt,
  };
  if (detail) out.phoneNumber = p; // full number only in single-contact responses, only to the owner
  return out;
};

module.exports = mongoose.model('TrustedContact', trustedContactSchema);