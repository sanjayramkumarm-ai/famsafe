const router = require('express').Router();
const rateLimit = require('express-rate-limit');
const AppSetting = require('../models/AppSetting');
const Announcement = require('../models/Announcement');
const { asyncH } = require('../utils/asyncHandler');

const limiter = rateLimit({ windowMs: 60 * 1000, max: process.env.NODE_ENV === 'test' ? 1000 : 60, standardHeaders: true, legacyHeaders: false });

// Public, no login: only non-sensitive app info.
router.get('/config', limiter, asyncH(async (req, res) => {
  const now = new Date();
  const [s, live] = await Promise.all([
    AppSetting.findOne({ key: 'app' }).lean(),
    Announcement.find({ active: true, startsAt: { $lte: now }, $or: [{ endsAt: null }, { endsAt: { $gt: now } }] })
      .sort({ createdAt: -1 }).limit(5).select('title message severity createdAt').lean(),
  ]);
  const c = s || {};
  res.set('Cache-Control', 'public, max-age=60');
  res.json({
    latestVersion: c.latestVersion || '',
    minSupportedVersion: c.minSupportedVersion || '',
    downloadUrl: c.downloadUrl || '',
    releaseNotes: c.releaseNotes || '',
    supportEmail: c.supportEmail || '',
    maintenance: { enabled: !!c.maintenanceMode, message: c.maintenanceMode ? (c.maintenanceMessage || '') : '' },
    announcements: live.map((a) => ({ id: a._id, title: a.title, message: a.message, severity: a.severity, createdAt: a.createdAt })),
  });
}));

module.exports = router;