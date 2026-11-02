const router = require('express').Router();
const rateLimit = require('express-rate-limit');
const jwt = require('jsonwebtoken');
const { JWT_SECRET, JWT_REFRESH_SECRET, ACCESS_TOKEN_TTL, REFRESH_TOKEN_TTL_SECONDS } = require('../config/env');
const { parsePhone } = require('../utils/phone');
const { auth, loadUser } = require('../middleware/auth');
const { asyncH } = require('../utils/asyncHandler');

const pwLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: process.env.NODE_ENV === 'test' ? 1000 : 5,
  keyGenerator: (req) => String(req.userId || 'anon'),
  message: { error: 'Too many password attempts. Please try again in 15 minutes.' },
});

router.use(auth, loadUser);

const view = (u) => ({ name: u.name, email: u.email, phoneNumber: u.phoneNumber || '' });

router.get('/profile', (req, res) => res.json({ profile: view(req.user) }));

router.patch('/profile', asyncH(async (req, res) => {
  const b = req.body || {};
  const u = req.user;
  if (b.name !== undefined) {
    const n = String(b.name).trim().replace(/\s+/g, ' ');
    if (n.length < 2 || n.length > 60) return res.status(400).json({ error: 'Name must be 2 to 60 characters' });
    u.name = n;
  }
  if (b.phoneNumber !== undefined) {
    const raw = String(b.phoneNumber || '').trim();
    if (raw === '') {
      u.phoneNumber = '';
    } else {
      const p = parsePhone(raw, 'IN');
      if (!p) return res.status(400).json({ error: 'Enter a valid mobile number (include the country code, e.g. +91...)' });
      u.phoneNumber = p.e164;
    }
  }
  await u.save();
  res.json({ profile: view(u) });
}));

router.post('/password', pwLimiter, asyncH(async (req, res) => {
  const { currentPassword, newPassword } = req.body || {};
  const u = req.user;
  if (typeof newPassword !== 'string' || newPassword.length < 8 || newPassword.length > 128) {
    return res.status(400).json({ error: 'New password must be 8 to 128 characters' });
  }
  if (!(await u.checkPassword(String(currentPassword || '')))) {
    return res.status(403).json({ error: 'Current password is incorrect' });
  }
  if (newPassword === currentPassword) {
    return res.status(400).json({ error: 'New password must be different from the current one' });
  }
  await u.setPassword(newPassword);
  // New refresh token replaces the old one, so every OTHER signed-in device is logged out.
  const accessToken = jwt.sign({ sub: String(u._id) }, JWT_SECRET, { expiresIn: ACCESS_TOKEN_TTL, issuer: 'famsafe' });
  const refreshToken = jwt.sign({ sub: String(u._id), typ: 'refresh' }, JWT_REFRESH_SECRET,
    { expiresIn: REFRESH_TOKEN_TTL_SECONDS, issuer: 'famsafe' });
  await u.setRefreshToken(refreshToken);
  await u.save();
  res.json({ ok: true, accessToken, refreshToken });
}));

const sessionLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: process.env.NODE_ENV === 'test' ? 1000 : 10,
  keyGenerator: (req) => String(req.userId || 'anon'),
  message: { error: 'Too many attempts. Please try again later.' },
});

// Replaces the stored refresh token, so refresh tokens on every OTHER device stop working.
// This device gets new tokens in the response.
router.post('/sessions/revoke-others', sessionLimiter, asyncH(async (req, res) => {
  const u = req.user;
  const accessToken = jwt.sign({ sub: String(u._id) }, JWT_SECRET, { expiresIn: ACCESS_TOKEN_TTL, issuer: 'famsafe' });
  const refreshToken = jwt.sign({ sub: String(u._id), typ: 'refresh' }, JWT_REFRESH_SECRET,
    { expiresIn: REFRESH_TOKEN_TTL_SECONDS, issuer: 'famsafe' });
  await u.setRefreshToken(refreshToken);
  await u.save();
  res.json({ ok: true, accessToken, refreshToken });
}));

module.exports = router;