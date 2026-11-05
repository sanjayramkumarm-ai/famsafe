// One-time bootstrap. Run on the server machine by someone with database access. There is NO web signup.
// Usage: node scripts/create-super-admin.js you@example.com "Your Name"
require('../src/config/env');
const mongoose = require('mongoose');
const connectDB = require('../src/config/db');
const AdminUser = require('../src/models/AdminUser');
const AuditLog = require('../src/models/AuditLog');
const { passwordProblem } = require('../src/utils/adminPassword');
const { askHidden } = require('./_prompt');

(async () => {
  const email = String(process.argv[2] || '').trim().toLowerCase();
  const name = String(process.argv[3] || 'Super Admin').trim().slice(0, 60);
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) {
    console.error('Usage: node scripts/create-super-admin.js <email> "<Full Name>"'); process.exit(1);
  }
  await connectDB();
  if (await AdminUser.exists({ role: 'super_admin' })) {
    console.error('A Super Admin already exists. Additional admins are created from Admin Management.');
    await mongoose.disconnect(); process.exit(1);
  }
  const pw = await askHidden('Password (min 12 characters): ');
  const pw2 = await askHidden('Repeat password: ');
  const problem = passwordProblem(pw);
  if (problem || pw !== pw2) {
    console.error(problem || 'Passwords do not match.'); await mongoose.disconnect(); process.exit(1);
  }
  const admin = new AdminUser({ name, email, role: 'super_admin' });
  await admin.setPassword(pw);
  await admin.save();
  await AuditLog.create({ adminId: admin._id, adminEmail: email, adminRole: 'super_admin', action: 'admin.bootstrap', targetType: 'admin', targetId: String(admin._id) });
  console.log('Super Admin created:', email);
  await mongoose.disconnect();
})().catch((e) => { console.error(e.message); process.exit(1); });