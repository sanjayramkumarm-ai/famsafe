const crypto = require('crypto');
require('../config/env');
const AdminSession = require('../models/AdminSession');
const AdminUser = require('../models/AdminUser');
const { can } = require('../config/adminPermissions');
const { audit } = require('../services/adminAudit');

const COOKIE = 'fs_admin';
const IDLE_MS = 2 * 60 * 60 * 1000; // non-"remember me" sessions expire after 2h without activity
const sha256 = (s) => crypto.createHash('sha256').update(s).digest('hex');
const allowedOrigins = () => (process.env.FAMSAFE_ADMIN_ORIGINS || '').split(',').map((s) => s.trim()).filter(Boolean);

function parseCookies(header = '') {
  const out = {};
  for (const part of String(header).split(';')) {
    const i = part.indexOf('=');
    if (i < 1) continue;
    try { out[part.slice(0, i).trim()] = decodeURIComponent(part.slice(i + 1).trim()); } catch { /* ignore bad cookie */ }
  }
  return out;
}

function sessionCookieOptions(maxAgeMs) {
  const o = { httpOnly: true, secure: process.env.NODE_ENV === 'production', sameSite: 'strict', path: '/' };
  if (maxAgeMs) o.maxAge = maxAgeMs;
  return o;
}

function requestId(req, res, next) {
  req.requestId = crypto.randomUUID();
  res.setHeader('X-Request-Id', req.requestId);
  next();
}

// CSRF defence (on top of SameSite=Strict): browser requests must come from an allowed origin,
// and any state-changing request must carry a custom header that cross-site forms cannot set.
function originGuard(req, res, next) {
  const origin = req.headers.origin;
  if (origin && !allowedOrigins().includes(origin)) return res.status(403).json({ error: 'Origin not allowed' });
  if (!['GET', 'HEAD', 'OPTIONS'].includes(req.method) && req.headers['x-famsafe-admin'] !== '1') {
    return res.status(403).json({ error: 'Missing admin request header' });
  }
  next();
}

async function requireAdmin(req, res, next) {
  try {
    const raw = parseCookies(req.headers.cookie)[COOKIE];
    if (!raw) return res.status(401).json({ error: 'Authentication required' });
    const session = await AdminSession.findOne({ tokenHash: sha256(raw), revokedAt: null, expiresAt: { $gt: new Date() } });
    if (!session) return res.status(401).json({ error: 'Session expired. Please sign in again.' });
    if (!session.remember && Date.now() - session.lastSeenAt.getTime() > IDLE_MS) {
      session.revokedAt = new Date(); await session.save();
      return res.status(401).json({ error: 'Session expired. Please sign in again.' });
    }
    const admin = await AdminUser.findById(session.adminId);
    if (!admin || admin.status !== 'active') return res.status(401).json({ error: 'Account unavailable' });
    if (Date.now() - session.lastSeenAt.getTime() > 60 * 1000) { session.lastSeenAt = new Date(); await session.save(); }
    req.admin = admin; req.adminSession = session;
    next();
  } catch (e) { next(e); }
}

// Every protected admin API uses this, after requireAdmin. Enforced on the server, never just in the UI.
const requirePerm = (perm) => async (req, res, next) => {
  if (req.admin.mustChangePassword) {
    return res.status(403).json({ error: 'Password change required', code: 'PASSWORD_CHANGE_REQUIRED' });
  }
  if (!can(req.admin.role, perm)) {
    await audit(req, 'admin.access.denied', { result: 'denied', targetType: 'permission', targetId: perm });
    return res.status(403).json({ error: 'You do not have permission to do this' });
  }
  next();
};

module.exports = { COOKIE, sha256, sessionCookieOptions, requestId, originGuard, requireAdmin, requirePerm };