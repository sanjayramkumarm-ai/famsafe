const router = require('express').Router();
const mongoose = require('mongoose');
const User = require('../models/User');
const Family = require('../models/Family');
const TrustedAlert = require('../models/TrustedAlert');
const EmergencyAlert = require('../models/EmergencyAlert');
const LocationShare = require('../models/LocationShare');
const LastLocation = require('../models/LastLocation');
const Journey = require('../models/Journey');
const Notification = require('../models/Notification');
const AuditLog = require('../models/AuditLog');
const AdminUser = require('../models/AdminUser');
const AdminSession = require('../models/AdminSession');
const { requireAdmin, requirePerm } = require('../middleware/adminAuth');
const { audit } = require('../services/adminAudit');
const { asyncH } = require('../utils/asyncHandler');

router.use(requireAdmin);

const TZ = 'Asia/Kolkata';
const dayKey = (d) => new Date(d).toLocaleDateString('en-CA', { timeZone: TZ });
const maskPhone = (p) => (p ? '\u2022\u2022\u2022\u2022' + String(p).slice(-4) : '');

async function perDay(Model, field, since) {
  const rows = await Model.aggregate([
    { $match: { [field]: { $gte: since } } },
    { $group: { _id: { $dateToString: { format: '%Y-%m-%d', date: '$' + field, timezone: TZ } }, n: { $sum: 1 } } },
  ]);
  return Object.fromEntries(rows.map((r) => [r._id, r.n]));
}
function fill(map, days) {
  const out = [];
  for (let i = days - 1; i >= 0; i--) { const k = dayKey(Date.now() - i * 864e5); out.push({ date: k, count: map[k] || 0 }); }
  return out;
}
const groupCount = (rows) => rows.map((r) => ({ label: String(r._id), value: r.n }));

// ---------- Analytics ----------
router.get('/analytics', requirePerm('analytics.view'), asyncH(async (req, res) => {
  const days = [7, 30, 90].includes(parseInt(req.query.days, 10)) ? parseInt(req.query.days, 10) : 30;
  const since = new Date(Date.now() - days * 864e5);
  const [signups, sos, fam, method, verification, sizes] = await Promise.all([
    perDay(User, 'createdAt', since),
    perDay(TrustedAlert, 'createdAt', since),
    perDay(EmergencyAlert, 'createdAt', since),
    User.aggregate([{ $match: { accountStatus: { $ne: 'deleted' } } }, { $group: { _id: { $cond: [{ $ifNull: ['$googleId', false] }, 'Google', 'Email'] }, n: { $sum: 1 } } }]),
    User.aggregate([{ $match: { accountStatus: { $ne: 'deleted' } } }, { $group: { _id: '$verificationStatus', n: { $sum: 1 } } }]),
    Family.aggregate([{ $project: { n: { $size: { $ifNull: ['$memberIds', []] } } } }, { $group: { _id: '$n', n: { $sum: 1 } } }, { $sort: { _id: 1 } }]),
  ]);
  res.json({
    days,
    signups: fill(signups, days), sos: fill(sos, days), emergencies: fill(fam, days),
    signInMethod: groupCount(method), verification: groupCount(verification),
    familySizes: sizes.map((r) => ({ label: `${r._id} member${r._id === 1 ? '' : 's'}`, value: r.n })),
  });
}));

// ---------- System health ----------
router.get('/health', requirePerm('health.view'), asyncH(async (req, res) => {
  const t0 = Date.now(); let dbOk = false; let dbMs = null;
  try { await mongoose.connection.db.admin().ping(); dbOk = true; dbMs = Date.now() - t0; } catch { /* reported below */ }
  const dayAgo = mongoose.Types.ObjectId.createFromTime(Math.floor((Date.now() - 864e5) / 1000));
  const models = [['Users', User], ['Families', Family], ['SOS alerts', TrustedAlert], ['Family emergencies', EmergencyAlert],
    ['Location sharing records', LocationShare], ['Stored last locations', LastLocation], ['Journeys kept', Journey], ['App notifications', Notification], ['Admin activity logs', AuditLog]];
  const [active, failed, denied, locked, ...counts] = await Promise.all([
    AdminSession.countDocuments({ revokedAt: null, expiresAt: { $gt: new Date() } }),
    AuditLog.countDocuments({ action: 'admin.login.failed', _id: { $gte: dayAgo } }),
    AuditLog.countDocuments({ action: 'admin.access.denied', _id: { $gte: dayAgo } }),
    AdminUser.countDocuments({ lockedUntil: { $gt: new Date() } }),
    ...models.map(([, M]) => M.estimatedDocumentCount()),
  ]);
  res.json({
    time: new Date(),
    db: { ok: dbOk, ms: dbMs, state: ['disconnected', 'connected', 'connecting', 'disconnecting'][mongoose.connection.readyState] || 'unknown' },
    server: { uptimeSeconds: Math.round(process.uptime()), node: process.version, env: process.env.NODE_ENV || 'development', memoryMb: Math.round(process.memoryUsage().rss / 1048576) },
    admin: { activeSessions: active, failedLogins24h: failed, denied24h: denied, lockedAdmins: locked },
    records: models.map(([name], i) => ({ id: name, name, count: counts[i] })),
  });
}));

// ---------- CSV reports (Super Admin only: 'reports.export' is held only by '*') ----------
const LIMIT = 20000;
const cell = (v) => {
  if (v == null) return '';
  let s = v instanceof Date ? v.toISOString() : String(v);
  if (/^[=+\-@\t\r]/.test(s)) s = "'" + s; // stop spreadsheet formula injection
  return '"' + s.replace(/"/g, '""') + '"';
};
const REPORTS = {
  users: async () => ({
    header: ['Name', 'Email', 'Phone (masked)', 'Status', 'Verified', 'Sign-in method', 'Joined'],
    rows: (await User.find().select('name email phoneNumber accountStatus verificationStatus googleId createdAt').sort({ createdAt: -1 }).limit(LIMIT).lean())
      .map((u) => [u.name, u.email, maskPhone(u.phoneNumber), u.accountStatus, u.verificationStatus === 'verified' ? 'yes' : 'no', u.googleId ? 'Google' : 'Email', u.createdAt]),
  }),
  families: async () => ({
    header: ['Family', 'Owner', 'Owner email', 'Members', 'Capacity', 'Created'],
    rows: (await Family.find().select('name managerId memberIds maxMembers createdAt').populate('managerId', 'name email').sort({ createdAt: -1 }).limit(LIMIT).lean())
      .map((f) => [f.name, f.managerId ? f.managerId.name : '', f.managerId ? f.managerId.email : '', (f.memberIds || []).length, f.maxMembers, f.createdAt]),
  }),
  sos: async () => ({
    header: ['Code', 'User', 'User email', 'Status', 'Mode', 'Location shared', 'Started', 'Ended'],
    rows: (await TrustedAlert.find().select('alertCode status mode shareLocation createdAt resolvedAt cancelledAt').populate('userId', 'name email').sort({ createdAt: -1 }).limit(LIMIT).lean())
      .map((a) => [a.alertCode, a.userId ? a.userId.name : '', a.userId ? a.userId.email : '', a.status, a.mode, a.shareLocation ? 'yes' : 'no', a.createdAt, a.resolvedAt || a.cancelledAt || '']),
  }),
  emergencies: async () => ({
    header: ['User', 'Family', 'Status', 'Started', 'Acknowledged', 'Resolved'],
    rows: (await EmergencyAlert.find().select('status createdAt acknowledgedAt resolvedAt').populate('userId', 'name').populate('familyId', 'name').sort({ createdAt: -1 }).limit(LIMIT).lean())
      .map((a) => [a.userId ? a.userId.name : '', a.familyId ? a.familyId.name : '', a.status, a.createdAt, a.acknowledgedAt || '', a.resolvedAt || '']),
  }),
  logs: async () => ({
    header: ['Time', 'Admin', 'Role', 'Action', 'Result', 'Target type', 'Target id', 'Reason'],
    rows: (await AuditLog.find().sort({ _id: -1 }).limit(LIMIT).lean())
      .map((l) => [l.createdAt || l._id.getTimestamp(), l.adminEmail, l.adminRole, l.action, l.result || 'success', l.targetType, l.targetId, l.reason]),
  }),
};

router.get('/reports/:name', requirePerm('reports.export'), asyncH(async (req, res) => {
  const make = Object.prototype.hasOwnProperty.call(REPORTS, req.params.name) ? REPORTS[req.params.name] : null;
  if (!make) return res.status(404).json({ error: 'Unknown report' });
  const { header, rows } = await make();
  await audit(req, 'report.export', { targetType: 'report', targetId: req.params.name, meta: { rows: rows.length } });
  const body = '\uFEFF' + [header, ...rows].map((r) => r.map(cell).join(',')).join('\r\n');
  res.setHeader('Content-Type', 'text/csv; charset=utf-8');
  res.setHeader('Content-Disposition', `attachment; filename="famsafe-${req.params.name}-${dayKey(Date.now())}.csv"`);
  res.send(body);
}));

module.exports = router;