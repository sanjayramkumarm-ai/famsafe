const router = require('express').Router();
const rateLimit = require('express-rate-limit');
const TrustedAlert = require('../models/TrustedAlert');
const svc = require('../services/trustedAlert.service');
const { auth, loadUser } = require('../middleware/auth');
const { asyncH } = require('../utils/asyncHandler');

const isId = (v) => /^[a-f0-9]{24}$/i.test(String(v));
const idGuard = (req, res, next) => (isId(req.params.id) ? next() : res.status(400).json({ error: 'Invalid alert id' }));
const lim = (max, msg) => rateLimit({
  windowMs: 60 * 1000, max: process.env.NODE_ENV === 'test' ? 1000 : max,
  keyGenerator: (req) => String(req.userId || 'anon'), message: { error: msg },
});

const sosLimiter = rateLimit({
  windowMs: 10 * 60 * 1000,
  max: process.env.NODE_ENV === 'test' ? 1000 : 10,
  keyGenerator: (req) => String(req.userId || 'anon'),
  message: { error: 'Too many SOS requests. If this is a real emergency, call your local emergency number.' },
});
const locLimiter = lim(30, 'Too many location updates');

router.use(auth, loadUser);

router.post('/', sosLimiter, asyncH(async (req, res) => {
  const out = await svc.dispatch(req.user, req.body || {});
  if (out.duplicate) {
    return res.status(409).json({ error: 'You already have an active SOS alert.', duplicate: true, alert: out.alert });
  }
  res.status(out.noRecipients ? 200 : 201).json(out);
}));

router.get('/', asyncH(async (req, res) => res.json({ alerts: await svc.history(req.user) })));
router.get('/active', asyncH(async (req, res) => res.json(await svc.active(req.user))));

function finishRoute(fn) {
  return asyncH(async (req, res) => {
    const r = await fn(req.user, req.params.id);
    if (r.notFound) return res.status(404).json({ error: 'Alert not found' });
    if (r.notActive) return res.status(409).json({ error: 'This alert has already ended' });
    res.json({ ok: true, locationLinkRevoked: true, results: r.results });
  });
}
router.post('/:id/cancel', idGuard, finishRoute(svc.cancel));
router.post('/:id/resolve', idGuard, finishRoute(svc.resolve));

router.post('/:id/stop-sharing', idGuard, asyncH(async (req, res) => {
  const r = await svc.stopSharing(req.user, req.params.id);
  if (r.notFound) return res.status(404).json({ error: 'Alert not found' });
  if (r.notSharing) return res.status(409).json({ error: 'Location is not being shared for this alert' });
  res.json({ ok: true, alert: r.alert });
}));

router.post('/:id/location', locLimiter, idGuard, asyncH(async (req, res) => {
  const r = await svc.updateLocation(req.user, req.params.id, req.body || {});
  if (r.notFound) return res.status(404).json({ error: 'Alert not found' });
  if (r.invalid) return res.status(400).json({ error: 'Invalid coordinates' });
  if (r.ended) return res.status(410).json({ error: 'Location sharing has ended', ended: true });
  res.json({ ok: true, expiresAt: r.expiresAt });
}));

router.get('/:id', idGuard, asyncH(async (req, res) => {
  const alert = await TrustedAlert.findOne({ _id: req.params.id, userId: req.user._id });
  if (!alert) return res.status(404).json({ error: 'Alert not found' });
  res.json(await svc.detail(alert));
}));

module.exports = router;