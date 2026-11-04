const mongoose = require('mongoose');
const bcrypt = require('bcryptjs');

const userSchema = new mongoose.Schema(
  {
    name: { type: String, required: true, trim: true, maxlength: 60 },
    email: { type: String, required: true, unique: true, lowercase: true, trim: true },
    phoneNumber: { type: String, default: '' },
    passwordHash: { type: String, default: '', required: function () { return !this.googleId; } },
    googleId: { type: String, unique: true, sparse: true },
    profileImage: { type: String, default: '' },
    fcmToken: { type: String, default: '' },
    verificationStatus: { type: String, enum: ['pending', 'verified'], default: 'pending' },
    accountStatus: { type: String, enum: ['active', 'deactivated', 'deleted'], default: 'active' },
    refreshTokenHash: { type: String, default: null },
  },
  { timestamps: true }
);

userSchema.methods.setPassword = async function (plain) {
  this.passwordHash = await bcrypt.hash(plain, 12);
};
userSchema.methods.checkPassword = function (plain) {
  if (!this.passwordHash) return Promise.resolve(false);
  return bcrypt.compare(plain, this.passwordHash);
};
userSchema.methods.setRefreshToken = async function (token) {
  this.refreshTokenHash = await bcrypt.hash(token, 10);
};
userSchema.methods.checkRefreshToken = async function (token) {
  if (!this.refreshTokenHash) return false;
  return bcrypt.compare(token, this.refreshTokenHash);
};

userSchema.methods.toPublic = function () {
  return {
    id: this._id,
    name: this.name,
    email: this.email,
    phoneNumber: this.phoneNumber,
    profileImage: this.profileImage,
    verificationStatus: this.verificationStatus,
    accountStatus: this.accountStatus,
  };
};

module.exports = mongoose.model('User', userSchema);
