const router = require('express').Router();
const rateLimit = require('express-rate-limit');
const TrustedAlert = require('../models/TrustedAlert');
const NotificationRecord = require('../models/NotificationRecord');
const svc = require('../services/trustedAlert.service');
const { auth, loadUser } = require('../middleware/auth');
const { asyncH } = require('../utils/asyncHandler');

const isId = (v) => /^[a-f0-9]{24}$/i.test(String(v));

const sosLimiter = rateLimit({
  windowMs: 10 * 60 * 1000,
  max: process.env.NODE_ENV === 'test' ? 1000 : 10,
  keyGenerator: (req) => String(req.userId || 'anon'),
  message: { error: 'Too many SOS requests. If this is a real emergency, call your local emergency number.' },
});

router.use(auth, loadUser);

router.post('/', sosLimiter, asyncH(async (req, res) => {
  const out = await svc.dispatch(req.user, req.body || {});
  res.status(out.noRecipients ? 200 : 201).json(out);
}));

router.post('/:id/cancel', asyncH(async (req, res) => {
  if (!isId(req.params.id)) return res.status(400).json({ error: 'Invalid alert id' });
  const r = await svc.cancel(req.user, req.params.id);
  if (r.notFound) return res.status(404).json({ error: 'Alert not found' });
  if (r.notActive) return res.status(409).json({ error: 'This alert is already cancelled' });
  res.json({ ok: true, locationLinkRevoked: true, results: r.results });
}));

router.get('/:id', asyncH(async (req, res) => {
  if (!isId(req.params.id)) return res.status(400).json({ error: 'Invalid alert id' });
  const alert = await TrustedAlert.findOne({ _id: req.params.id, userId: req.user._id })
    .select('alertCode status mode shareLocation shareExpiresAt shareRevokedAt cancelledAt createdAt');
  if (!alert) return res.status(404).json({ error: 'Alert not found' });
  const recs = await NotificationRecord.find({ alertId: alert._id }).populate('contactId', 'contactName emergencyPriority');
  res.json({
    alert,
    notifications: recs.map((r) => ({
      contactName: r.contactId ? r.contactId.contactName : 'Deleted contact',
      priority: r.contactId ? r.contactId.emergencyPriority : null,
      channel: r.channel, kind: r.kind, status: r.status, attemptedAt: r.attemptedAt,
    })),
  });
}));

module.exports = router;