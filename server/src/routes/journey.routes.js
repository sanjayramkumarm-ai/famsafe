const router = require('express').Router();
const rateLimit = require('express-rate-limit');
const svc = require('../services/journey.service');
const geo = require('../services/geo.service');
const { auth, loadUser } = require('../middleware/auth');
const { asyncH } = require('../utils/asyncHandler');

const isId = (v) => /^[a-f0-9]{24}$/i.test(String(v));
const idGuard = (req, res, next) => (isId(req.params.id) ? next() : res.status(400).json({ error: 'Invalid journey id' }));
const lim = (windowMs, max, msg) => rateLimit({
  windowMs, max: process.env.NODE_ENV === 'test' ? 1000 : max,
  keyGenerator: (req) => String(req.userId || 'anon'), message: { error: msg },
});
const searchLimiter = lim(60 * 1000, 20, 'Too many searches. Please slow down.');
const routeLimiter = lim(60 * 1000, 20, 'Too many route requests. Please slow down.');
const startLimiter = lim(10 * 60 * 1000, 10, 'Too many journey starts. Please try again later.');
const locLimiter = lim(60 * 1000, 60, 'Too many location updates');

function send(res, r, ok = 200) {
  if (r.fail) {
    const { status, error, ...rest } = r.fail;
    return res.status(status).json({ error, ...rest });
  }
  return res.status(ok).json(r);
}
const num = (v) => (v === undefined || v === '' ? NaN : Number(v));

router.use(auth, loadUser);

// ---------- search and routing (server-side proxies, so provider URLs and keys stay configurable) ----------
router.get('/search', searchLimiter, asyncH(async (req, res) => {
  const r = await geo.search(req.query.q);
  if (r.invalid) return res.status(400).json({ error: 'Type at least 3 characters to search' });
  if (r.rateLimited) return res.status(429).json({ error: 'The search service is busy. Try again in a moment.' });
  if (r.unavailable) return res.status(502).json({ error: 'Place search is unavailable right now. Check your connection and try again.' });
  res.json({ results: r.results });
}));

router.get('/reverse', searchLimiter, asyncH(async (req, res) => {
  const r = await geo.reverse(num(req.query.lat), num(req.query.lon));
  if (r.invalid) return res.status(400).json({ error: 'Invalid coordinates' });
  if (r.rateLimited) return res.status(429).json({ error: 'The search service is busy. Try again in a moment.' });
  if (r.unavailable) return res.status(502).json({ error: 'Could not look up that address' });
  res.json({ name: r.name });
}));

router.get('/route', routeLimiter, asyncH(async (req, res) => {
  const r = await geo.route(
    { latitude: num(req.query.fromLat), longitude: num(req.query.fromLon) },
    { latitude: num(req.query.toLat), longitude: num(req.query.toLon) },
    String(req.query.profile || 'driving')
  );
  if (r.invalid) return res.status(400).json({ error: 'Invalid route request' });
  if (r.noRoute) return res.status(404).json({ error: 'No route was found between these places', noRoute: true });
  if (r.rateLimited) return res.status(429).json({ error: 'The routing service is busy. Try again in a moment.' });
  if (r.unavailable) return res.status(502).json({ error: 'Route calculation is unavailable right now. Check your connection and try again.' });
  res.json({ routes: r.routes });
}));

// ---------- journeys (every query is scoped to the signed-in user) ----------
router.post('/', startLimiter, asyncH(async (req, res) => send(res, await svc.start(req.user, req.body || {}), 201)));
router.get('/active', asyncH(async (req, res) => res.json(await svc.active(req.user))));
router.get('/family/:familyId', asyncH(async (req, res) => {
  if (!isId(req.params.familyId)) return res.status(400).json({ error: 'Invalid family id' });
  return send(res, await svc.familyJourneys(req.user, req.params.familyId));
}));
router.get('/', asyncH(async (req, res) => res.json(await svc.history(req.user))));
router.get('/:id', idGuard, asyncH(async (req, res) => send(res, await svc.detail(req.user, req.params.id))));

router.post('/:id/location', locLimiter, idGuard, asyncH(async (req, res) =>
  send(res, await svc.updateLocation(req.user, req.params.id, req.body || {}))));
router.post('/:id/check-in', idGuard, asyncH(async (req, res) => send(res, await svc.checkIn(req.user, req.params.id))));
router.post('/:id/extend', idGuard, asyncH(async (req, res) =>
  send(res, await svc.extend(req.user, req.params.id, req.body && req.body.minutes))));
router.post('/:id/complete', idGuard, asyncH(async (req, res) =>
  send(res, await svc.finish(req.user, req.params.id, 'completed', { arrived: !!(req.body && req.body.arrived === true) }))));
router.post('/:id/cancel', idGuard, asyncH(async (req, res) => send(res, await svc.finish(req.user, req.params.id, 'cancelled'))));
router.post('/:id/revoke-sharing', idGuard, asyncH(async (req, res) =>
  send(res, await svc.revokeSharing(req.user, req.params.id, req.body && req.body.contactId))));

module.exports = router;