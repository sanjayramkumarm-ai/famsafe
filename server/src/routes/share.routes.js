const router = require('express').Router();
const rateLimit = require('express-rate-limit');
const TrustedAlert = require('../models/TrustedAlert');
const User = require('../models/User');
const { hmac } = require('../utils/fieldCrypto');
const { asyncH } = require('../utils/asyncHandler');

const limiter = rateLimit({ windowMs: 60 * 1000, max: process.env.NODE_ENV === 'test' ? 1000 : 60 });

const esc = (s) => String(s).replace(/[&<>"']/g, (ch) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch]));
const page = (title, inner) =>
  `<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">` +
  `<meta name="robots" content="noindex,nofollow"><title>${esc(title)}</title>` +
  `<style>body{font-family:system-ui,sans-serif;background:#0b1230;color:#e8eaf6;display:flex;justify-content:center;padding:32px}` +
  `.c{max-width:420px;background:#131c45;border-radius:16px;padding:24px}a{color:#b39dff}</style></head>` +
  `<body><div class="c">${inner}</div></body></html>`;

function gone(res) {
  return res.status(410).type('html').send(page('Link no longer active', '<h2>This link is no longer active</h2><p>The sender may have cancelled the alert, or the link has expired.</p>'));
}

// Temporary, revocable location link. Shows the position captured when SOS was sent.
router.get('/:token', limiter, asyncH(async (req, res) => {
  res.set({ 'Cache-Control': 'no-store', 'Referrer-Policy': 'no-referrer', 'X-Robots-Tag': 'noindex' });
  const t = String(req.params.token || '');
  if (!/^[A-Za-z0-9_-]{20,64}$/.test(t)) return gone(res);
  const alert = await TrustedAlert.findOne({ shareTokenHash: hmac('share:' + t) });
  if (!alert || alert.status !== 'active' || alert.shareRevokedAt || !alert.shareExpiresAt || alert.shareExpiresAt.getTime() <= Date.now()) {
    return gone(res);
  }
  if (typeof alert.latitude !== 'number' || typeof alert.longitude !== 'number') return gone(res);
  const user = await User.findById(alert.userId).select('name');
  const lat = alert.latitude.toFixed(5);
  const lng = alert.longitude.toFixed(5);
  const when = alert.createdAt.toUTCString();
  res.type('html').send(page('SOS location',
    `<h2>${esc(user ? user.name : 'Someone')} sent an SOS</h2>` +
    `<p>Location captured at ${esc(when)}.</p>` +
    `<p><a href="https://www.openstreetmap.org/?mlat=${lat}&amp;mlon=${lng}#map=16/${lat}/${lng}">Open in map</a></p>` +
    `<p style="font-size:12px;opacity:.7">This link expires automatically and stops working if the sender cancels.</p>`));
}));

module.exports = router;