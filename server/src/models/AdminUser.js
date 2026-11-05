const mongoose = require('mongoose');
const bcrypt = require('bcryptjs');
const { ROLES } = require('../config/adminPermissions');

const schema = new mongoose.Schema(
  {
    name: { type: String, required: true, trim: true, maxlength: 60 },
    email: { type: String, required: true, unique: true, lowercase: true, trim: true },
    passwordHash: { type: String, required: true },
    role: { type: String, enum: ROLES, required: true },
    status: { type: String, enum: ['active', 'disabled'], default: 'active' },
    failedLoginCount: { type: Number, default: 0 },
    lockedUntil: { type: Date, default: null },
    lastLoginAt: { type: Date, default: null },
    lastLoginIp: { type: String, default: '' },
    passwordChangedAt: { type: Date, default: null },
    mustChangePassword: { type: Boolean, default: false },
    createdBy: { type: mongoose.Schema.Types.ObjectId, ref: 'AdminUser', default: null },
  },
  { timestamps: true }
);

schema.methods.setPassword = async function (plain) {
  this.passwordHash = await bcrypt.hash(plain, 12);
  this.passwordChangedAt = new Date();
};
schema.methods.checkPassword = function (plain) {
  return bcrypt.compare(String(plain || ''), this.passwordHash);
};
schema.methods.toPublic = function () {
  return {
    id: this._id, name: this.name, email: this.email, role: this.role, status: this.status,
    mustChangePassword: this.mustChangePassword, lastLoginAt: this.lastLoginAt,
  };
};

module.exports = mongoose.model('AdminUser', schema);