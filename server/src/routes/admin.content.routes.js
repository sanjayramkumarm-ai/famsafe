const router = require('express').Router();
const mongoose = require('mongoose');
const AppSetting = require('../models/AppSetting');
const Announcement = require('../models/Announcement');
const { requireAdmin, requirePerm } = require('../middleware/adminAuth');
const { audit } = require('../services/adminAudit');
const { asyncH } = require('../utils/asyncHandler');

router.use(requireAdmin);

const VER = /^\d{1,3}\.\d{1,3}\.\d{1,3}$/;
const cmp = (a, b) => { const x = a.split('.').map(Number), y = b.split('.').map(Number); for (let i = 0; i < 3; i++) if (x[i] !== y[i]) return x[i] - y[i]; return 0; };
const getSettings = () => AppSetting.findOneAndUpdate({ key: 'app' }, { $setOnInsert: { key: 'app' } }, { upsert: true, new: true, setDefaultsOnInsert: true }).lean();
const view = (s) => ({
  latestVersion: s.latestVersion, minSupportedVersion: s.minSupportedVersion, downloadUrl: s.downloadUrl, releaseNotes: s.releaseNotes,
  supportEmail: s.supportEmail, maintenanceMode: !!s.maintenanceMode, maintenanceMessage: s.maintenanceMessage, updatedAt: s.updatedAt,
});

// ---------- App version info ----------
router.get('/app-settings', requirePerm('app.view'), asyncH(async (req, res) => {
  res.json({ settings: view(await getSettings()) });
}));

router.put('/app-settings/version', requirePerm('app.manage'), asyncH(async (req, res) => {
  const b = req.body || {};
  const latest = String(b.latestVersion || '').trim();
  const min = String(b.minSupportedVersion || '').trim();
  const url = String(b.downloadUrl || '').trim();
  const notes = String(b.releaseNotes || '').trim().slice(0, 1000);
  if (!VER.test(latest)) return res.status(400).json({ error: 'Latest version must look like 1.2.3' });
  if (min && !VER.test(min)) return res.status(400).json({ error: 'Minimum version must look like 1.0.0' });
  if (min && cmp(min, latest) > 0) return res.status(400).json({ error: 'Minimum supported version cannot be higher than the latest version' });
  if (url && !/^https:\/\/[^\s]+$/i.test(url)) return res.status(400).json({ error: 'Download link must start with https://' });
  const before = await getSettings();
  const after = await AppSetting.findOneAndUpdate({ key: 'app' }, { $set: { latestVersion: latest, minSupportedVersion: min, downloadUrl: url, releaseNotes: notes, updatedBy: req.admin._id } }, { new: true }).lean();
  await audit(req, 'app.version.update', { targetType: 'app', targetId: 'app', meta: { from: before.latestVersion, to: latest, minSupported: min } });
  res.json({ settings: view(after) });
}));

// ---------- General settings (Super Admin only: 'settings.manage' is held only by '*') ----------
router.get('/general-settings', requirePerm('settings.manage'), asyncH(async (req, res) => {
  res.json({ settings: view(await getSettings()) });
}));

router.put('/general-settings', requirePerm('settings.manage'), asyncH(async (req, res) => {
  const b = req.body || {};
  const email = String(b.supportEmail || '').trim().toLowerCase();
  const msg = String(b.maintenanceMessage || '').trim().slice(0, 300);
  if (typeof b.maintenanceMode !== 'boolean') return res.status(400).json({ error: 'Maintenance mode must be on or off' });
  if (email && !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) return res.status(400).json({ error: 'Enter a valid support email' });
  if (b.maintenanceMode && msg.length < 3) return res.status(400).json({ error: 'Write a message users will see during maintenance' });
  const before = await getSettings();
  const after = await AppSetting.findOneAndUpdate({ key: 'app' }, { $set: { supportEmail: email, maintenanceMode: b.maintenanceMode, maintenanceMessage: msg, updatedBy: req.admin._id } }, { new: true }).lean();
  await audit(req, 'app.general.update', { targetType: 'app', targetId: 'app', meta: { maintenanceFrom: !!before.maintenanceMode, maintenanceTo: b.maintenanceMode } });
  res.json({ settings: view(after) });
}));

// ---------- Announcements ----------
const statusOf = (a, now) => (!a.active ? 'off' : a.endsAt && a.endsAt <= now ? 'expired' : a.startsAt > now ? 'scheduled' : 'live');

router.get('/announcements', requirePerm('app.view'), asyncH(async (req, res) => {
  const now = new Date();
  const rows = await Announcement.find().sort({ createdAt: -1 }).limit(100).lean();
  res.json({ announcements: rows.map((a) => ({ id: a._id, title: a.title, message: a.message, severity: a.severity, status: statusOf(a, now), endsAt: a.endsAt, createdAt: a.createdAt, createdBy: a.createdByEmail })) });
}));

router.post('/announcements', requirePerm('announcements.manage'), asyncH(async (req, res) => {
  const b = req.body || {};
  const title = String(b.title || '').trim().slice(0, 80);
  const message = String(b.message || '').trim().slice(0, 500);
  if (title.length < 3) return res.status(400).json({ error: 'Title is required (3+ characters)' });
  if (message.length < 3) return res.status(400).json({ error: 'Message is required (3+ characters)' });
  if (!['info', 'warning'].includes(b.severity)) return res.status(400).json({ error: 'Choose a severity' });
  let endsAt = null;
  if (b.endsAt) {
    endsAt = new Date(b.endsAt);
    if (isNaN(endsAt.getTime()) || endsAt <= new Date()) return res.status(400).json({ error: 'End time must be in the future' });
  }
  const a = await Announcement.create({ title, message, severity: b.severity, endsAt, createdByEmail: req.admin.email });
  await audit(req, 'announcement.create', { targetType: 'announcement', targetId: a._id, meta: { severity: b.severity } });
  res.status(201).json({ ok: true });
}));

router.patch('/announcements/:id', requirePerm('announcements.manage'), asyncH(async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) return res.status(400).json({ error: 'Invalid id' });
  if (typeof (req.body || {}).active !== 'boolean') return res.status(400).json({ error: 'active must be true or false' });
  const a = await Announcement.findByIdAndUpdate(req.params.id, { $set: { active: req.body.active } }, { new: true });
  if (!a) return res.status(404).json({ error: 'Announcement not found' });
  await audit(req, 'announcement.toggle', { targetType: 'announcement', targetId: a._id, meta: { active: a.active } });
  res.json({ ok: true });
}));

router.delete('/announcements/:id', requirePerm('announcements.manage'), asyncH(async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) return res.status(400).json({ error: 'Invalid id' });
  const a = await Announcement.findByIdAndDelete(req.params.id);
  if (!a) return res.status(404).json({ error: 'Announcement not found' });
  await audit(req, 'announcement.delete', { targetType: 'announcement', targetId: a._id, meta: { title: a.title } });
  res.json({ ok: true });
}));

module.exports = router;