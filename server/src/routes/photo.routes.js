const express = require('express');
const rateLimit = require('express-rate-limit');
const ProfilePhoto = require('../models/ProfilePhoto');
const { auth, loadUser } = require('../middleware/auth');
const { asyncH } = require('../utils/asyncHandler');

const router = express.Router();
const MAX_BYTES = 2 * 1024 * 1024;

const upLimiter = rateLimit({
  windowMs: 10 * 60 * 1000,
  max: process.env.NODE_ENV === 'test' ? 1000 : 20,
  keyGenerator: (req) => String(req.userId || 'anon'),
  message: { error: 'Too many photo changes. Please try again later.' },
});

router.use(auth, loadUser);

// The type is decided from the file's own bytes, never from what the client claims.
function sniff(b) {
  if (b.length >= 3 && b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) return 'image/jpeg';
  if (b.length >= 8 && b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4e && b[3] === 0x47) return 'image/png';
  if (b.length >= 12 && b.toString('ascii', 0, 4) === 'RIFF' && b.toString('ascii', 8, 12) === 'WEBP') return 'image/webp';
  return null;
}

router.get('/', asyncH(async (req, res) => {
  const p = await ProfilePhoto.findOne({ userId: req.user._id });
  if (!p) return res.status(404).json({ error: 'No profile photo' });
  res.set({
    'Content-Type': p.contentType,
    'Cache-Control': 'private, no-cache',
    'X-Content-Type-Options': 'nosniff',
  });
  res.send(Buffer.from(p.data));
}));

router.put('/', upLimiter, express.raw({ type: () => true, limit: '2mb' }), asyncH(async (req, res) => {
  const body = req.body;
  if (!Buffer.isBuffer(body) || body.length === 0) return res.status(400).json({ error: 'No image received' });
  if (body.length > MAX_BYTES) return res.status(413).json({ error: 'Photo is too large (max 2 MB)' });
  const type = sniff(body);
  if (!type) return res.status(400).json({ error: 'Please upload a JPEG, PNG or WebP image' });
  await ProfilePhoto.findOneAndUpdate(
    { userId: req.user._id },
    { $set: { contentType: type, data: body } },
    { upsert: true, new: true, setDefaultsOnInsert: true }
  );
  res.json({ ok: true, bytes: body.length });
}));

router.delete('/', asyncH(async (req, res) => {
  await ProfilePhoto.deleteOne({ userId: req.user._id });
  res.json({ ok: true });
}));

module.exports = router;