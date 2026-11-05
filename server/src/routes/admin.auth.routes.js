const router = require('express').Router();
const crypto = require('crypto');
const bcrypt = require('bcryptjs');
const rateLimit = require('express-rate-limit');
const AdminUser = require('../models/AdminUser');
const AdminSession = require('../models/AdminSession');
const { permissionsFor } = require('../config/adminPermissions');
const { requireAdmin, sha256, sessionCookieOptions, COOKIE } = require('../middleware/adminAuth');
const { audit } = require('../services/adminAudit');
const { passwordProblem } = require('../utils/adminPassword');
const { asyncH } = require('../utils/asyncHandler');

const HOUR = 3600 * 1000;
const DUMMY_HASH = bcrypt.hashSync('not-a-real-password', 12); // keeps timing similar for unknown emails
const MAX_FAILS = 5;
const LOCK_MS = 15 * 60 * 1000;
const view = (a) => ({ ...a.toPublic(), permissions: permissionsFor(a.role) });

const mkLimiter = (max, message) => rateLimit({ windowMs: 15 * 60 * 1000, max, standardHeaders: true, legacyHeaders: false, message: { error: message } });
const loginLimiter = mkLimiter(10, 'Too many login attempts. Try again later.');
const pwLimiter = mkLimiter(10, 'Too many attempts. Try again later.');

router.post('/login', loginLimiter, asyncH(async (req, res) => {
  const { email, password, remember } = req.body || {};
  if (typeof email !== 'string' || typeof password !== 'string' || !email.trim() || !password) {
    return res.status(400).json({ error: 'Email and password are required' });
  }
  const admin = await AdminUser.findOne({ email: email.trim().toLowerCase() });
  const locked = !!(admin && admin.lockedUntil && admin.lockedUntil > new Date());
  const ok = await (admin ? admin.checkPassword(password) : bcrypt.compare(password, DUMMY_HASH));

  if (!admin || admin.status !== 'active' || locked || !ok) {
    if (admin && !locked && !ok) {
      admin.failedLoginCount += 1;
      if (admin.failedLoginCount >= MAX_FAILS) { admin.lockedUntil = new Date(Date.now() + LOCK_MS); admin.failedLoginCount = 0; }
      await admin.save();
    }
    await audit(req, 'admin.login.failed', {
      admin: admin || undefined, attemptedEmail: email, result: 'failure',
      meta: { locked, disabled: !!admin && admin.status !== 'active' },
    });
    return res.status(401).json({ error: 'Invalid email or password' }); // same answer for every failure
  }

  admin.failedLoginCount = 0; admin.lockedUntil = null;
  admin.lastLoginAt = new Date(); admin.lastLoginIp = req.ip || '';
  await admin.save();

  const raw = crypto.randomBytes(32).toString('base64url');
  const rememberMe = remember === true;
  const ttl = rememberMe ? 14 * 24 * HOUR : 8 * HOUR;
  await AdminSession.create({
    adminId: admin._id, tokenHash: sha256(raw), remember: rememberMe,
    expiresAt: new Date(Date.now() + ttl), ip: req.ip || '',
    userAgent: String(req.headers['user-agent'] || '').slice(0, 200),
  });
  res.cookie(COOKIE, raw, sessionCookieOptions(rememberMe ? ttl : 0));
  await audit(req, 'admin.login', { admin });
  res.json({ admin: view(admin) });
}));

router.get('/me', requireAdmin, (req, res) => res.json({ admin: view(req.admin) }));

router.post('/logout', requireAdmin, asyncH(async (req, res) => {
  req.adminSession.revokedAt = new Date();
  await req.adminSession.save();
  res.clearCookie(COOKIE, sessionCookieOptions());
  await audit(req, 'admin.logout');
  res.json({ ok: true });
}));

router.post('/change-password', pwLimiter, requireAdmin, asyncH(async (req, res) => {
  const { currentPassword, newPassword } = req.body || {};
  if (!(await req.admin.checkPassword(currentPassword))) {
    await audit(req, 'admin.password.change', { result: 'failure', reason: 'wrong current password' });
    return res.status(403).json({ error: 'Current password is incorrect' });
  }
  const problem = passwordProblem(newPassword);
  if (problem) return res.status(400).json({ error: problem });
  if (newPassword === currentPassword) return res.status(400).json({ error: 'New password must be different' });
  await req.admin.setPassword(newPassword);
  req.admin.mustChangePassword = false;
  await req.admin.save();
  await AdminSession.updateMany({ adminId: req.admin._id, _id: { $ne: req.adminSession._id }, revokedAt: null }, { revokedAt: new Date() });
  await audit(req, 'admin.password.change');
  res.json({ ok: true });
}));

module.exports = router;