const router = require('express').Router();
const User = require('../models/User');
const Notification = require('../models/Notification');
const AdminNotification = require('../models/AdminNotification');
const { requireAdmin, requirePerm } = require('../middleware/adminAuth');
const { can } = require('../config/adminPermissions');
const { audit } = require('../services/adminAudit');
const { asyncH } = require('../utils/asyncHandler');

router.use(requireAdmin);
const MAX_ALL = 5000;
const canAll = (a) => can(a.role, 'notifications.send');
const canOne = (a) => can(a.role, 'notifications.send') || can(a.role, 'users.notify');

router.get('/notifications', requirePerm('notifications.view'), asyncH(async (req, res) => {
  const rows = await AdminNotification.find().sort({ _id: -1 }).limit(50).lean();
  res.json({
    canAll: canAll(req.admin), canOne: canOne(req.admin),
    notifications: rows.map((n) => ({ id: n._id, title: n.title, message: n.message, audience: n.audience, recipient: n.recipientEmail, count: n.recipientCount, by: n.sentByEmail, at: n.createdAt })),
  });
}));

router.post('/notifications', requirePerm('notifications.view'), asyncH(async (req, res) => {
  const b = req.body || {};
  const title = String(b.title || '').trim().slice(0, 80);
  const message = String(b.message || '').trim().slice(0, 300);
  if (!['all', 'user'].includes(b.audience)) return res.status(400).json({ error: 'Choose who to send to' });
  if (title.length < 3) return res.status(400).json({ error: 'Title is required (3+ characters)' });
  if (message.length < 3) return res.status(400).json({ error: 'Message is required (3+ characters)' });
  const allowed = b.audience === 'all' ? canAll(req.admin) : canOne(req.admin);
  if (!allowed) {
    await audit(req, 'admin.access.denied', { result: 'denied', targetType: 'permission', targetId: 'notification.send.' + b.audience });
    return res.status(403).json({ error: 'You do not have permission to do this' });
  }
  let users; let email = '';
  if (b.audience === 'user') {
    email = String(b.email || '').trim().toLowerCase();
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) return res.status(400).json({ error: 'Enter the user email address' });
    const u = await User.findOne({ email, accountStatus: 'active' }).select('_id').lean();
    if (!u) return res.status(404).json({ error: 'No active user with that email' });
    users = [u];
  } else {
    const recent = await AdminNotification.exists({ audience: 'all', createdAt: { $gt: new Date(Date.now() - 10 * 60 * 1000) } });
    if (recent) return res.status(429).json({ error: 'A message to everyone was sent in the last 10 minutes. Please wait.' });
    users = await User.find({ accountStatus: 'active' }).select('_id').limit(MAX_ALL + 1).lean();
    if (users.length > MAX_ALL) return res.status(400).json({ error: `More than ${MAX_ALL} users. Broadcasting needs a queue first.` });
  }
  if (!users.length) return res.status(400).json({ error: 'There are no recipients' });
  await Notification.insertMany(users.map((u) => ({ recipientId: u._id, type: 'admin', title, message })));
  const rec = await AdminNotification.create({ title, message, audience: b.audience, recipientEmail: email, recipientCount: users.length, sentByEmail: req.admin.email });
  await audit(req, 'notification.send', { targetType: 'notification', targetId: rec._id, meta: { audience: b.audience, count: users.length } });
  res.status(201).json({ ok: true, count: users.length });
}));

module.exports = router;