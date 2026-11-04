const router = require('express').Router();
const jwt = require('jsonwebtoken');
const bcrypt = require('bcryptjs');
const rateLimit = require('express-rate-limit');
const { JWT_SECRET, JWT_REFRESH_SECRET, ACCESS_TOKEN_TTL, REFRESH_TOKEN_TTL_SECONDS } = require('../config/env');
const User = require('../models/User');
const { auth, loadUser } = require('../middleware/auth');
const { asyncH } = require('../utils/asyncHandler');

const authLimiter = rateLimit({ windowMs: 15 * 60 * 1000, max: 30, message: { error: 'Too many attempts, try later' } });
const passwordOk = (p) => typeof p === 'string' && p.length >= 8;

function signAccess(userId) {
  return jwt.sign({ sub: String(userId) }, JWT_SECRET, { expiresIn: ACCESS_TOKEN_TTL, issuer: 'famsafe' });
}
function signRefresh(userId) {
  return jwt.sign({ sub: String(userId), typ: 'refresh' }, JWT_REFRESH_SECRET,
    { expiresIn: REFRESH_TOKEN_TTL_SECONDS, issuer: 'famsafe' });
}

router.post('/register', authLimiter, asyncH(async (req, res) => {
  const { name, email, password, phoneNumber } = req.body || {};
  if (!name || !email || !passwordOk(password)) {
    return res.status(400).json({ error: 'Name, valid email, and password of 8+ characters required' });
  }
  if (await User.findOne({ email: email.toLowerCase() })) {
    return res.status(409).json({ error: 'Email already registered' });
  }
  const user = new User({ name, email, phoneNumber: phoneNumber || '' });
  await user.setPassword(password);
  await user.save();
  const accessToken = signAccess(user._id);
  const refreshToken = signRefresh(user._id);
  await user.setRefreshToken(refreshToken);
  await user.save();
  res.status(201).json({ user: user.toPublic(), accessToken, refreshToken });
}));

router.post('/login', authLimiter, asyncH(async (req, res) => {
  const { email, password } = req.body || {};
  const user = await User.findOne({ email: (email || '').toLowerCase() });
  if (!user || user.accountStatus !== 'active' || !(await user.checkPassword(password || ''))) {
    return res.status(401).json({ error: 'Invalid email or password' });
  }
  const accessToken = signAccess(user._id);
  const refreshToken = signRefresh(user._id);
  await user.setRefreshToken(refreshToken);
  await user.save();
  res.json({ user: user.toPublic(), accessToken, refreshToken });
}));

// Sign in / sign up with Google. The app sends a Firebase ID token; the server verifies it.
let firebaseAdminLib = null;
function getFirebaseAdmin() {
  if (firebaseAdminLib) return firebaseAdminLib;
  try {
    const { initializeApp, getApps } = require('firebase-admin/app');
    const { getAuth } = require('firebase-admin/auth');
    const app = getApps().length
      ? getApps()[0]
      : initializeApp({ projectId: process.env.FIREBASE_PROJECT_ID || 'famsafe-f03a9' });
    const authInstance = getAuth(app);
    firebaseAdminLib = { auth: () => authInstance };
    return firebaseAdminLib;
  } catch (e) {
    console.error('Firebase admin init failed:', e.message);
    return null;
  }
}

router.post('/google', authLimiter, asyncH(async (req, res) => {
  const { idToken } = req.body || {};
  if (!idToken || typeof idToken !== 'string') return res.status(400).json({ error: 'Google token required' });
  const admin = getFirebaseAdmin();
  if (!admin) return res.status(503).json({ error: 'Google sign-in is not configured on the server' });
  let decoded;
  try { decoded = await admin.auth().verifyIdToken(idToken); }
  catch { return res.status(401).json({ error: 'Google sign-in could not be verified' }); }
  if (!decoded.firebase || decoded.firebase.sign_in_provider !== 'google.com' || !decoded.email || decoded.email_verified !== true) {
    return res.status(401).json({ error: 'Google account email is not verified' });
  }
  const email = String(decoded.email).toLowerCase();
  const googleId = decoded.uid;
  let user = (await User.findOne({ googleId })) || (await User.findOne({ email }));
  if (user && user.accountStatus !== 'active') return res.status(401).json({ error: 'Account unavailable' });
  let created = false;
  if (!user) {
    const name = String(decoded.name || email.split('@')[0]).trim().slice(0, 60) || 'FamSafe user';
    user = new User({ name, email, googleId });
    created = true;
  } else if (!user.googleId) {
    user.googleId = googleId;
  }
  const accessToken = signAccess(user._id);
  const refreshToken = signRefresh(user._id);
  await user.setRefreshToken(refreshToken);
  await user.save();
  res.status(created ? 201 : 200).json({ user: user.toPublic(), accessToken, refreshToken });
}));

router.post('/refresh', asyncH(async (req, res) => {
  const { refreshToken } = req.body || {};
  if (!refreshToken) return res.status(401).json({ error: 'Refresh token required' });
  let payload;
  try { payload = jwt.verify(refreshToken, JWT_REFRESH_SECRET); }
  catch { return res.status(401).json({ error: 'Invalid refresh token' }); }
  const user = await User.findById(payload.sub);
  if (!user || !(await user.checkRefreshToken(refreshToken))) {
    return res.status(401).json({ error: 'Refresh token revoked' });
  }
  res.json({ accessToken: signAccess(user._id) });
}));

router.get('/me', auth, loadUser, (req, res) => res.json({ user: req.user.toPublic() }));

router.post('/logout', auth, loadUser, asyncH(async (req, res) => {
  req.user.refreshTokenHash = null;
  req.user.fcmToken = '';
  await req.user.save();
  res.json({ ok: true });
}));

// Account deletion (privacy requirement)
router.delete('/account', auth, loadUser, asyncH(async (req, res) => {
  const { password } = req.body || {};
  if (!(await req.user.checkPassword(password || ''))) {
    return res.status(403).json({ error: 'Password confirmation required' });
  }
  req.user.accountStatus = 'deleted';
  req.user.refreshTokenHash = null;
  await req.user.save();
  res.json({ ok: true });
}));

router.patch('/fcm-token', auth, loadUser, asyncH(async (req, res) => {
  req.user.fcmToken = String(req.body?.fcmToken || '').slice(0, 300);
  await req.user.save();
  res.json({ ok: true });
}));

module.exports = router;
