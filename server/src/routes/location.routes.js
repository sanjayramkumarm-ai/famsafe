const router = require('express').Router();
const Family = require('../models/Family');
const User = require('../models/User');
const LocationShare = require('../models/LocationShare');
const LocationUpdate = require('../models/LocationUpdate');
const { auth, loadUser } = require('../middleware/auth');
const { asyncH } = require('../utils/asyncHandler');

const ID_RE = /^[a-f0-9]{24}$/i;
const same = (a, b) => String(a) === String(b);
const STALE_MS = 5 * 60 * 1000; // older than 5 minutes = "last seen", not live

const rateLimit = require('express-rate-limit');
const locLimiter = rateLimit({
  windowMs: 60 * 1000,
  max: process.env.NODE_ENV === 'test' ? 1000 : 30,
  keyGenerator: (req) => String(req.userId || 'anon'),
  message: { error: 'Too many location updates' },
});

router.use(auth, loadUser);

// Turn sharing on or off for the caller. The same flag shows as consent on the Family screen.
router.patch('/sharing', asyncH(async (req, res) => {
  const { familyId, sharingEnabled } = req.body || {};
  if (!ID_RE.test(String(familyId))) return res.status(400).json({ error: 'Invalid family id' });
  if (typeof sharingEnabled !== 'boolean') return res.status(400).json({ error: 'sharingEnabled must be true or false' });

  const family = await Family.findById(familyId);
  if (!family || !family.memberIds.some((id) => same(id, req.user._id))) {
    return res.status(403).json({ error: 'Not a member of this family' });
  }
  await LocationShare.findOneAndUpdate(
    { userId: req.user._id },
    { $set: { familyId: family._id, sharingEnabled } },
    { upsert: true, new: true, setDefaultsOnInsert: true }
  );
  const r = await Family.updateOne(
    { _id: family._id, 'memberInfo.userId': req.user._id },
    { $set: { 'memberInfo.$.shareLocation': sharingEnabled } }
  );
  if (r.matchedCount === 0) {
    await Family.updateOne(
      { _id: family._id },
      { $push: { memberInfo: { userId: req.user._id, joinedAt: new Date(), shareLocation: sharingEnabled } } }
    );
  }
  try { require('../sockets')().to(`family:${family._id}`).emit('family:sharing', { userId: String(req.user._id), sharing: sharingEnabled }); } catch (_) {}
  res.json({ ok: true, sharingEnabled });
}));

// Store the caller's position. Refused unless the caller has switched sharing on.
router.post('/', locLimiter, asyncH(async (req, res) => {
  const { latitude, longitude, accuracy } = req.body || {};
  if (typeof latitude !== 'number' || typeof longitude !== 'number' ||
      latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) {
    return res.status(400).json({ error: 'Invalid coordinates' });
  }
  const share = await LocationShare.findOne({ userId: req.user._id });
  if (!share || !share.sharingEnabled) return res.status(403).json({ error: 'Location sharing is off' });

  const family = await Family.findOne({ _id: share.familyId, memberIds: req.user._id }).select('_id');
  if (!family) return res.status(403).json({ error: 'Not a member of this family' });

  const doc = await LocationUpdate.create({
    userId: req.user._id,
    familyId: family._id,
    latitude,
    longitude,
    accuracy: typeof accuracy === 'number' ? accuracy : null,
  });

  try {
    require('../sockets')().to(`family:${family._id}`).emit('family:location', {
      userId: String(req.user._id), latitude, longitude,
      accuracy: doc.accuracy, recordedAt: doc.recordedAt.toISOString(),
    });
  } catch (_) { /* sockets not ready: REST still works */ }

  res.status(201).json({ ok: true });
}));

// Latest position of every OTHER member who has sharing switched on.
router.get('/families/:familyId/locations', asyncH(async (req, res) => {
  const { familyId } = req.params;
  if (!ID_RE.test(String(familyId))) return res.status(400).json({ error: 'Invalid family id' });
  const family = await Family.findById(familyId);
  if (!family || !family.memberIds.some((id) => same(id, req.user._id))) {
    return res.status(403).json({ error: 'Not a member of this family' });
  }

  const shares = await LocationShare.find({
    familyId: family._id,
    sharingEnabled: true,
    userId: { $in: family.memberIds, $ne: req.user._id },
  });
  const users = await User.find({ _id: { $in: shares.map((s) => s.userId) }, accountStatus: 'active' }).select('name');
  const nameOf = new Map(users.map((u) => [String(u._id), u.name]));

  const locations = [];
  for (const s of shares) {
    if (!nameOf.has(String(s.userId))) continue;
    const last = await LocationUpdate.findOne({ userId: s.userId, familyId: family._id }).sort({ recordedAt: -1 });
    if (!last) continue;
    locations.push({
      userId: String(s.userId),
      name: nameOf.get(String(s.userId)),
      location: {
        latitude: last.latitude,
        longitude: last.longitude,
        accuracy: last.accuracy,
        recordedAt: last.recordedAt,
        stale: Date.now() - last.recordedAt.getTime() > STALE_MS,
      },
    });
  }
  res.json({ locations });
}));

module.exports = router;