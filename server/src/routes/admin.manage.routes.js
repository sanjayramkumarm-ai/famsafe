const router = require('express').Router();
const mongoose = require('mongoose');
const AdminUser = require('../models/AdminUser');
const AdminSession = require('../models/AdminSession');
const TrustedAlert = require('../models/TrustedAlert');
const EmergencyAlert = require('../models/EmergencyAlert');
const SosAudit = require('../models/SosAudit');
const { ROLES } = require('../config/adminPermissions');
const { requireAdmin, requirePerm } = require('../middleware/adminAuth');
const { audit } = require('../services/adminAudit');
const { passwordProblem } = require('../utils/adminPassword');
const { asyncH } = require('../utils/asyncHandler');

router.use(requireAdmin);

const ASSIGNABLE = ROLES.filter((r) => r !== 'super_admin');
const STALE_MIN = 60; // alerts younger than this cannot be closed by an admin
const reasonOf = (b) => String((b && b.reason) || '').trim().slice(0, 300);
const paging = (q) => {
  const page = Math.max(1, parseInt(q.page, 10) || 1);
  const limit = Math.min(50, Math.max(1, parseInt(q.limit, 10) || 20));
  return { page, limit, skip: (page - 1) * limit };
};
const row = (a) => ({
  id: a._id, name: a.name, email: a.email, role: a.role, status: a.status, mustChangePassword: a.mustChangePassword,
  lastLoginAt: a.lastLoginAt, createdAt: a.createdAt, locked: !!(a.lockedUntil && a.lockedUntil > new Date()),
});
const revokeSessions = (adminId) => AdminSession.updateMany({ adminId, revokedAt: null }, { revokedAt: new Date() });

// Loads the target admin and applies the safety rules shared by every admin-changing action.
async function loadTarget(req, res) {
  if (!mongoose.isValidObjectId(req.params.id)) { res.status(400).json({ error: 'Invalid admin id' }); return null; }
  const t = await AdminUser.findById(req.params.id);
  if (!t) { res.status(404).json({ error: 'Admin not found' }); return null; }
  if (String(t._id) === String(req.admin._id)) { res.status(400).json({ error: 'You cannot do this to your own account' }); return null; }
  if (t.role === 'super_admin') { res.status(403).json({ error: 'Super Admin accounts cannot be changed here' }); return null; }
  return t;
}

// ---------- Admin Management (Super Admin only: requires '*') ----------
router.get('/admins', requirePerm('admins.manage'), asyncH(async (req, res) => {
  const rows = await AdminUser.find().sort({ createdAt: 1 }).lean();
  res.json({ admins: rows.map(row), roles: ASSIGNABLE });
}));

router.post('/admins', requirePerm('admins.manage'), asyncH(async (req, res) => {
  const b = req.body || {};
  const name = String(b.name || '').trim().slice(0, 60);
  const email = String(b.email || '').trim().toLowerCase();
  if (!name) return res.status(400).json({ error: 'Name is required' });
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) return res.status(400).json({ error: 'Enter a valid email address' });
  if (!ASSIGNABLE.includes(b.role)) return res.status(400).json({ error: 'Choose a valid role' });
  const problem = passwordProblem(b.password);
  if (problem) return res.status(400).json({ error: problem });
  if (await AdminUser.exists({ email })) return res.status(409).json({ error: 'An admin with that email already exists' });
  const a = new AdminUser({ name, email, role: b.role, mustChangePassword: true, createdBy: req.admin._id });
  await a.setPassword(b.password);
  try { await a.save(); } catch (e) {
    if (e && e.code === 11000) return res.status(409).json({ error: 'An admin with that email already exists' });
    throw e;
  }
  await audit(req, 'admin.create', { targetType: 'admin', targetId: a._id, meta: { email, role: b.role } });
  res.status(201).json({ admin: row(a) });
}));

router.patch('/admins/:id/status', requirePerm('admins.manage'), asyncH(async (req, res) => {
  const t = await loadTarget(req, res); if (!t) return;
  const { status } = req.body || {};
  const reason = reasonOf(req.body);
  if (!['active', 'disabled'].includes(status)) return res.status(400).json({ error: 'Status must be active or disabled' });
  if (status === 'disabled' && reason.length < 3) return res.status(400).json({ error: 'A reason is required to disable an admin' });
  const from = t.status;
  t.status = status;
  if (status === 'active') { t.failedLoginCount = 0; t.lockedUntil = null; }
  await t.save();
  if (status === 'disabled') await revokeSessions(t._id);
  await audit(req, 'admin.status.change', { targetType: 'admin', targetId: t._id, reason, meta: { from, to: status } });
  res.json({ admin: row(t) });
}));

router.patch('/admins/:id/role', requirePerm('admins.manage'), asyncH(async (req, res) => {
  const t = await loadTarget(req, res); if (!t) return;
  const { role } = req.body || {};
  if (!ASSIGNABLE.includes(role)) return res.status(400).json({ error: 'Choose a valid role' });
  const from = t.role;
  if (from === role) return res.json({ admin: row(t) });
  t.role = role; await t.save();
  await audit(req, 'admin.role.change', { targetType: 'admin', targetId: t._id, meta: { from, to: role } });
  res.json({ admin: row(t) });
}));

router.post('/admins/:id/reset-password', requirePerm('admins.manage'), asyncH(async (req, res) => {
  const t = await loadTarget(req, res); if (!t) return;
  const problem = passwordProblem((req.body || {}).password);
  if (problem) return res.status(400).json({ error: problem });
  await t.setPassword(req.body.password);
  t.mustChangePassword = true; t.failedLoginCount = 0; t.lockedUntil = null;
  await t.save();
  await revokeSessions(t._id);
  await audit(req, 'admin.password.reset', { targetType: 'admin', targetId: t._id });
  res.json({ ok: true });
}));

// ---------- Alerts Management ----------
router.get('/alerts', requirePerm('alerts.view'), asyncH(async (req, res) => {
  const now = Date.now();
  const [sos, fam] = await Promise.all([
    TrustedAlert.find({ status: 'active' }).select('alertCode createdAt shareLocation').sort({ createdAt: -1 }).limit(100).populate('userId', 'name email').lean(),
    EmergencyAlert.find({ status: { $in: ['active', 'acknowledged'] } }).select('status createdAt acknowledgedAt').sort({ createdAt: -1 }).limit(100).populate('userId', 'name email').populate('familyId', 'name').lean(),
  ]);
  const age = (d) => Math.floor((now - new Date(d).getTime()) / 60000);
  res.json({
    staleMinutes: STALE_MIN,
    sos: sos.map((a) => ({ id: a._id, code: a.alertCode, user: a.userId ? a.userId.name : 'Deleted user', userEmail: a.userId ? a.userId.email : '', createdAt: a.createdAt, ageMinutes: age(a.createdAt), canClose: age(a.createdAt) >= STALE_MIN })),
    family: fam.map((a) => ({ id: a._id, status: a.status, user: a.userId ? a.userId.name : 'Deleted user', family: a.familyId ? a.familyId.name : 'Unknown', createdAt: a.createdAt, ageMinutes: age(a.createdAt), canClose: age(a.createdAt) >= STALE_MIN })),
  });
}));

async function closeAlert(req, res, kind) {
  if (!mongoose.isValidObjectId(req.params.id)) return res.status(400).json({ error: 'Invalid alert id' });
  const reason = reasonOf(req.body);
  if (reason.length < 3) return res.status(400).json({ error: 'A reason is required to close an alert' });
  const now = new Date();
  const cutoff = new Date(now.getTime() - STALE_MIN * 60000);
  const Model = kind === 'sos' ? TrustedAlert : EmergencyAlert;
  const open = kind === 'sos' ? { status: 'active' } : { status: { $in: ['active', 'acknowledged'] } };
  const set = kind === 'sos' ? { status: 'resolved', resolvedAt: now, shareRevokedAt: now } : { status: 'resolved', resolvedAt: now };
  const doc = await Model.findOneAndUpdate({ _id: req.params.id, ...open, createdAt: { $lte: cutoff } }, { $set: set }, { new: true });
  if (!doc) {
    const exists = await Model.exists({ _id: req.params.id, ...open });
    return exists
      ? res.status(409).json({ error: `Only alerts open for ${STALE_MIN} minutes or more can be closed by an admin` })
      : res.status(404).json({ error: 'Open alert not found' });
  }
  if (kind === 'sos') {
    try { await SosAudit.create({ userId: doc.userId, alertId: doc._id, action: 'admin_closed', meta: { adminId: String(req.admin._id) } }); }
    catch (e) { console.error('[sos audit]', e.message); }
  }
  await audit(req, `alert.${kind}.close`, { targetType: kind === 'sos' ? 'sos_alert' : 'family_emergency', targetId: doc._id, reason });
  res.json({ ok: true });
}
router.post('/alerts/sos/:id/close', requirePerm('alerts.manage'), asyncH((req, res) => closeAlert(req, res, 'sos')));
router.post('/alerts/family/:id/close', requirePerm('alerts.manage'), asyncH((req, res) => closeAlert(req, res, 'family')));

// ---------- Emergency Reports (family emergencies; no coordinates) ----------
router.get('/emergency-reports', requirePerm('alerts.view'), asyncH(async (req, res) => {
  const { page, limit, skip } = paging(req.query);
  const f = {};
  if (['active', 'acknowledged', 'resolved', 'cancelled'].includes(req.query.status)) f.status = req.query.status;
  const [total, byStatus, ack, rows] = await Promise.all([
    EmergencyAlert.countDocuments(f),
    EmergencyAlert.aggregate([{ $group: { _id: '$status', n: { $sum: 1 } } }]),
    EmergencyAlert.aggregate([
      { $match: { acknowledgedAt: { $ne: null } } },
      { $group: { _id: null, avgMs: { $avg: { $subtract: ['$acknowledgedAt', '$createdAt'] } } } },
    ]),
    EmergencyAlert.find(f).select('status createdAt acknowledgedAt resolvedAt').sort({ createdAt: -1 }).skip(skip).limit(limit)
      .populate('userId', 'name').populate('familyId', 'name').lean(),
  ]);
  const counts = Object.fromEntries(byStatus.map((s) => [s._id, s.n]));
  res.json({
    counts, avgAckMinutes: ack[0] && ack[0].avgMs != null ? Math.round((ack[0].avgMs / 60000) * 10) / 10 : null,
    reports: rows.map((a) => ({ id: a._id, status: a.status, user: a.userId ? a.userId.name : 'Deleted user', family: a.familyId ? a.familyId.name : 'Unknown', createdAt: a.createdAt, acknowledgedAt: a.acknowledgedAt, resolvedAt: a.resolvedAt })),
    total, page, pages: Math.max(1, Math.ceil(total / limit)),
  });
}));

module.exports = router;