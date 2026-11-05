// Recovery when an admin is locked out (no email provider exists yet).
// Usage: node scripts/reset-admin-password.js admin@example.com
require('../src/config/env');
const mongoose = require('mongoose');
const connectDB = require('../src/config/db');
const AdminUser = require('../src/models/AdminUser');
const AdminSession = require('../src/models/AdminSession');
const AuditLog = require('../src/models/AuditLog');
const { passwordProblem } = require('../src/utils/adminPassword');
const { askHidden } = require('./_prompt');

(async () => {
  const email = String(process.argv[2] || '').trim().toLowerCase();
  if (!email) { console.error('Usage: node scripts/reset-admin-password.js <email>'); process.exit(1); }
  await connectDB();
  const admin = await AdminUser.findOne({ email });
  if (!admin) { console.error('No admin with that email.'); await mongoose.disconnect(); process.exit(1); }
  const pw = await askHidden('New temporary password (min 12 characters): ');
  const problem = passwordProblem(pw);
  if (problem) { console.error(problem); await mongoose.disconnect(); process.exit(1); }
  await admin.setPassword(pw);
  admin.mustChangePassword = true; admin.failedLoginCount = 0; admin.lockedUntil = null;
  await admin.save();
  await AdminSession.updateMany({ adminId: admin._id, revokedAt: null }, { revokedAt: new Date() });
  await AuditLog.create({ adminId: admin._id, adminEmail: email, adminRole: admin.role, action: 'admin.password.reset.cli', targetType: 'admin', targetId: String(admin._id) });
  console.log('Password reset. The admin must choose a new password at next sign-in. All sessions revoked.');
  await mongoose.disconnect();
})().catch((e) => { console.error(e.message); process.exit(1); });