const router = require('express').Router();
const mongoose = require('mongoose');
const User = require('../models/User');
const Family = require('../models/Family');
const TrustedAlert = require('../models/TrustedAlert');
const EmergencyAlert = require('../models/EmergencyAlert');
const LocationShare = require('../models/LocationShare');
const LastLocation = require('../models/LastLocation');
const Journey = require('../models/Journey');
const AuditLog = require('../models/AuditLog');
const { requireAdmin, requirePerm } = require('../middleware/adminAuth');
const { audit } = require('../services/adminAudit');
const { asyncH } = require('../utils/asyncHandler');

router.use(requireAdmin);

const esc = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const paging = (q) => {
  const page = Math.max(1, parseInt(q.page, 10) || 1);
  const limit = Math.min(50, Math.max(1, parseInt(q.limit, 10) || 20));
  return { page, limit, skip: (page - 1) * limit };
};
const pagesOf = (total, limit) => Math.max(1, Math.ceil(total / limit));
const maskPhone = (p) => (p ? '\u2022\u2022\u2022\u2022' + String(p).slice(-4) : '');
const day = (d) => new Date(d).toLocaleDateString('en-CA', { timeZone: 'Asia/Kolkata' });

// ---------- Dashboard ----------
router.get('/dashboard', requirePerm('dashboard.view'), asyncH(async (req, res) => {
  const now = Date.now();
  const d7 = new Date(now - 7 * 864e5), d14 = new Date(now - 14 * 864e5);
  const [totalUsers, activeUsers, deactivated, new7, families, activeSos, activeEmerg, sharingOn, activeJourneys, signups, recent] = await Promise.all([
    User.countDocuments({ accountStatus: { $ne: 'deleted' } }),
    User.countDocuments({ accountStatus: 'active' }),
    User.countDocuments({ accountStatus: 'deactivated' }),
    User.countDocuments({ createdAt: { $gte: d7 } }),
    Family.countDocuments(),
    TrustedAlert.countDocuments({ status: 'active' }),
    EmergencyAlert.countDocuments({ status: { $in: ['active', 'acknowledged'] } }),
    LocationShare.countDocuments({ sharingEnabled: true }),
    Journey.countDocuments({ open: true }),
    User.aggregate([
      { $match: { createdAt: { $gte: d14 } } },
      { $group: { _id: { $dateToString: { format: '%Y-%m-%d', date: '$createdAt', timezone: 'Asia/Kolkata' } }, n: { $sum: 1 } } },
    ]),
    TrustedAlert.find().sort({ createdAt: -1 }).limit(5).populate('userId', 'name').lean(),
  ]);
  const byDay = Object.fromEntries(signups.map((s) => [s._id, s.n]));
  const series = [];
  for (let i = 13; i >= 0; i--) { const k = day(now - i * 864e5); series.push({ date: k, count: byDay[k] || 0 }); }
  res.json({
    stats: { totalUsers, activeUsers, deactivated, newUsers7d: new7, families, activeSos, activeFamilyEmergencies: activeEmerg, sharingOn, activeJourneys },
    signups: series,
    recentSos: recent.map((a) => ({ id: a._id, code: a.alertCode, status: a.status, user: a.userId ? a.userId.name : 'Deleted user', createdAt: a.createdAt })),
  });
}));

// ---------- Users ----------
router.get('/users', requirePerm('users.view'), asyncH(async (req, res) => {
  const { page, limit, skip } = paging(req.query);
  const f = {};
  const q = String(req.query.q || '').trim().slice(0, 80);
  if (q) f.$or = [{ name: new RegExp(esc(q), 'i') }, { email: new RegExp(esc(q), 'i') }];
  if (['active', 'deactivated', 'deleted'].includes(req.query.status)) f.accountStatus = req.query.status;
  const [total, rows] = await Promise.all([
    User.countDocuments(f),
    User.find(f).select('name email phoneNumber accountStatus verificationStatus googleId createdAt').sort({ createdAt: -1 }).skip(skip).limit(limit).lean(),
  ]);
  res.json({
    users: rows.map((u) => ({ id: u._id, name: u.name, email: u.email, phone: maskPhone(u.phoneNumber), accountStatus: u.accountStatus, verified: u.verificationStatus === 'verified', google: !!u.googleId, createdAt: u.createdAt })),
    total, page, pages: pagesOf(total, limit),
  });
}));

router.patch('/users/:id/status', requirePerm('users.manage'), asyncH(async (req, res) => {
  const { id } = req.params;
  const { status } = req.body || {};
  const reason = String((req.body && req.body.reason) || '').trim().slice(0, 300);
  if (!mongoose.isValidObjectId(id)) return res.status(400).json({ error: 'Invalid user id' });
  if (!['active', 'deactivated'].includes(status)) return res.status(400).json({ error: 'Status must be active or deactivated' });
  if (status === 'deactivated' && reason.length < 3) return res.status(400).json({ error: 'A reason is required to deactivate a user' });
  const user = await User.findById(id).select('accountStatus').lean();
  if (!user) return res.status(404).json({ error: 'User not found' });
  if (user.accountStatus === 'deleted') return res.status(400).json({ error: 'Deleted accounts cannot be changed' });
  if (user.accountStatus === status) return res.json({ ok: true, accountStatus: status });
  const set = { accountStatus: status };
  if (status === 'deactivated') set.refreshTokenHash = null;
  await User.updateOne({ _id: id }, { $set: set });
  await audit(req, 'user.status.change', { targetType: 'user', targetId: id, reason, meta: { from: user.accountStatus, to: status } });
  res.json({ ok: true, accountStatus: status });
}));

// ---------- Families ----------
router.get('/families', requirePerm('families.view'), asyncH(async (req, res) => {
  const { page, limit, skip } = paging(req.query);
  const f = {};
  const q = String(req.query.q || '').trim().slice(0, 80);
  if (q) f.name = new RegExp(esc(q), 'i');
  const [total, rows] = await Promise.all([
    Family.countDocuments(f),
    Family.find(f).select('name managerId memberIds maxMembers createdAt').sort({ createdAt: -1 }).skip(skip).limit(limit).populate('managerId', 'name email').lean(),
  ]);
  res.json({
    families: rows.map((x) => ({ id: x._id, name: x.name, owner: x.managerId ? x.managerId.name : 'Unknown', ownerEmail: x.managerId ? x.managerId.email : '', members: (x.memberIds || []).length, maxMembers: x.maxMembers, createdAt: x.createdAt })),
    total, page, pages: pagesOf(total, limit),
  });
}));

router.get('/families/:id', requirePerm('families.view'), asyncH(async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) return res.status(400).json({ error: 'Invalid family id' });
  const fam = await Family.findById(req.params.id).select('name managerId memberIds memberInfo maxMembers createdAt').populate('memberIds', 'name email accountStatus').lean();
  if (!fam) return res.status(404).json({ error: 'Family not found' });
  const share = Object.fromEntries((fam.memberInfo || []).map((m) => [String(m.userId), !!m.shareLocation]));
  res.json({
    id: fam._id, name: fam.name, maxMembers: fam.maxMembers, createdAt: fam.createdAt,
    members: (fam.memberIds || []).map((u) => ({ id: u._id, name: u.name, email: u.email, accountStatus: u.accountStatus, isOwner: String(u._id) === String(fam.managerId), sharesLocation: !!share[String(u._id)] })),
  });
}));

// ---------- Location sharing statistics (counts only, never coordinates) ----------
router.get('/location-stats', requirePerm('location.view'), asyncH(async (req, res) => {
  const recent = new Date(Date.now() - 15 * 60 * 1000);
  const [totalUsers, sharingOn, sharingOff, updatedRecently, withLocation] = await Promise.all([
    User.countDocuments({ accountStatus: 'active' }),
    LocationShare.countDocuments({ sharingEnabled: true }),
    LocationShare.countDocuments({ sharingEnabled: false }),
    LastLocation.countDocuments({ receivedAt: { $gte: recent } }),
    LastLocation.countDocuments(),
  ]);
  res.json({ totalUsers, sharingOn, sharingOff, updatedRecently, withLocation });
}));

// ---------- SOS (status only, no coordinates, no phone numbers) ----------
router.get('/sos', requirePerm('sos.view'), asyncH(async (req, res) => {
  const { page, limit, skip } = paging(req.query);
  const f = {};
  if (['active', 'cancelled', 'resolved'].includes(req.query.status)) f.status = req.query.status;
  const [total, active, rows] = await Promise.all([
    TrustedAlert.countDocuments(f),
    TrustedAlert.countDocuments({ status: 'active' }),
    TrustedAlert.find(f).select('alertCode status mode shareLocation locationAvailable createdAt resolvedAt cancelledAt').sort({ createdAt: -1 }).skip(skip).limit(limit).populate('userId', 'name email').lean(),
  ]);
  res.json({
    activeCount: active,
    alerts: rows.map((a) => ({ id: a._id, code: a.alertCode, status: a.status, mode: a.mode, sharedLocation: a.shareLocation, hadLocation: a.locationAvailable, user: a.userId ? a.userId.name : 'Deleted user', userEmail: a.userId ? a.userId.email : '', createdAt: a.createdAt, endedAt: a.resolvedAt || a.cancelledAt || null })),
    total, page, pages: pagesOf(total, limit),
  });
}));

// ---------- Activity logs (Super Admin only: only that role holds '*') ----------
router.get('/activity-logs', requirePerm('logs.view'), asyncH(async (req, res) => {
  const { page, limit, skip } = paging(req.query);
  const f = {};
  const q = String(req.query.q || '').trim().slice(0, 80);
  if (q) f.$or = [{ action: new RegExp(esc(q), 'i') }, { adminEmail: new RegExp(esc(q), 'i') }];
  const [total, rows] = await Promise.all([
    AuditLog.countDocuments(f),
    AuditLog.find(f).sort({ _id: -1 }).skip(skip).limit(limit).lean(),
  ]);
  res.json({
    logs: rows.map((l) => ({ id: l._id, at: l.createdAt || l._id.getTimestamp(), admin: l.adminEmail || '', role: l.adminRole || '', action: l.action, result: l.result || 'success', targetType: l.targetType || '', targetId: l.targetId || '', reason: l.reason || '' })),
    total, page, pages: pagesOf(total, limit),
  });
}));

module.exports = router;