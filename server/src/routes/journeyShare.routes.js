const router = require('express').Router();
const rateLimit = require('express-rate-limit');
const Journey = require('../models/Journey');
const JourneyContact = require('../models/JourneyContact');
const User = require('../models/User');
const svc = require('../services/journey.service');
const { hmac } = require('../utils/fieldCrypto');
const { asyncH } = require('../utils/asyncHandler');

const limiter = rateLimit({ windowMs: 60 * 1000, max: process.env.NODE_ENV === 'test' ? 1000 : 60 });

const esc = (s) => String(s).replace(/[&<>"']/g, (ch) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch]));
const page = (title, inner, refresh) =>
  `<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">` +
  `<meta name="robots" content="noindex,nofollow">` + (refresh ? `<meta http-equiv="refresh" content="${refresh}">` : '') +
  `<title>${esc(title)}</title>` +
  `<style>body{font-family:system-ui,sans-serif;background:#000;color:#e8eaf6;display:flex;justify-content:center;padding:32px}` +
  `.c{max-width:440px;background:#14141c;border-radius:16px;padding:24px}a{color:#b39dff}</style></head>` +
  `<body><div class="c">${inner}</div></body></html>`;

function gone(res) {
  return res.status(410).type('html').send(page('Link no longer active',
    '<h2>This link is no longer active</h2><p>The journey has ended, sharing was stopped, or the link has expired.</p>'));
}
const osm = (lat, lng) => `https://www.openstreetmap.org/?mlat=${lat}&amp;mlon=${lng}#map=16/${lat}/${lng}`;

// Temporary link for ONE selected trusted contact. Valid only while the journey is open and sharing is active.
router.get('/:token', limiter, asyncH(async (req, res) => {
  res.set({ 'Cache-Control': 'no-store', 'Referrer-Policy': 'no-referrer', 'X-Robots-Tag': 'noindex' });
  const t = String(req.params.token || '');
  if (!/^[A-Za-z0-9_-]{20,64}$/.test(t)) return gone(res);
  const jc = await JourneyContact.findOne({ tokenHash: hmac('jshare:' + t), sharingStatus: 'active' });
  if (!jc) return gone(res);
  const j = await Journey.findOne({ _id: jc.journeyId, open: true });
  if (!j || !j.shareUntil || j.shareUntil.getTime() <= Date.now()) return gone(res);
  const u = await User.findById(j.userId).select('name');
  const s = svc.shape(j);

  let state = 'On the way';
  if (j.status === 'missed_checkin') state = 'Has not confirmed arrival yet. This is not an emergency alert, but please try to reach them.';
  else if (Date.now() > j.expectedArrival.getTime()) state = 'Past the expected arrival time';

  let loc = '<p>No location update received yet.</p>';
  if (s.lastLocation) {
    const lat = s.lastLocation.latitude.toFixed(5);
    const lng = s.lastLocation.longitude.toFixed(5);
    const acc = typeof s.lastLocation.accuracy === 'number' ? ` (accuracy about ${Math.round(s.lastLocation.accuracy)} m)` : '';
    loc = `<p>Latest location: ${esc(new Date(s.lastLocation.recordedAt).toUTCString())}${esc(acc)}.<br>` +
      `<a href="${osm(lat, lng)}">Open latest location in map</a></p>`;
  }
  const startLink = s.start ? `<p><a href="${osm(s.start.latitude.toFixed(5), s.start.longitude.toFixed(5))}">Starting location</a></p>` : '';
  const destLink = s.destination ? `<a href="${osm(s.destination.latitude.toFixed(5), s.destination.longitude.toFixed(5))}">Destination on map</a>` : '';

  res.type('html').send(page('Journey',
    `<h2>${esc(u ? u.name : 'Someone')} is travelling</h2>` +
    `<p><b>To:</b> ${esc(s.destinationName)}<br>${destLink}</p>` +
    `<p><b>Started:</b> ${esc(svc.fmtTime(j.startedAt))}<br><b>Expected arrival:</b> ${esc(svc.fmtTime(j.expectedArrival))}</p>` +
    `<p><b>Status:</b> ${esc(state)}</p>` + loc + startLink +
    `<p style="font-size:12px;opacity:.7">This page refreshes every 30 seconds. The link stops working when the journey ends, if the traveller stops sharing, or when it expires.</p>`, 30));
}));

module.exports = router;