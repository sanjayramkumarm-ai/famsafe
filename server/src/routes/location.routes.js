const router = require('express').Router();
const rateLimit = require('express-rate-limit');
const Family = require('../models/Family');
const User = require('../models/User');
const LocationShare = require('../models/LocationShare');
const LocationUpdate = require('../models/LocationUpdate');
const LastLocation = require('../models/LastLocation');
const { auth, loadUser } = require('../middleware/auth');
const { asyncH } = require('../utils/asyncHandler');

const ID_RE = /^[a-f0-9]{24}$/i;
const same = (a, b) => String(a) === String(b);
const STALE_MS = 150 * 1000; // older than 2.5 minutes = "last known", not live
const MAX_ACCURACY_M = 1000; // worse than this is rejected as unusable

const mkLimiter = (max) => rateLimit({
  windowMs: 60 * 1000,
  max: process.env.NODE_ENV === 'test' ? 1000 : max,
  keyGenerator: (req) => String(req.userId || 'anon'),
  message: { error: 'Too many location updates' },
});
const locLimiter = mkLimiter(40);
const batchLimiter = mkLimiter(10);

router.use(auth, loadUser);

const isNum = (v) => typeof v === 'number' && Number.isFinite(v);

// Returns a clean point or null. Never alters the coordinates.
function parsePoint(b) {
  if (!b || typeof b !== 'object') return null;
  const { latitude, longitude } = b;
  if (!isNum(latitude) || !isNum(longitude)) return null;
  if (latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) return null;
  if (latitude === 0 && longitude === 0) return null;
  const accuracy = isNum(b.accuracy) && b.accuracy >= 0 ? b.accuracy : null;
  if (accuracy !== null && accuracy > MAX_ACCURACY_M) return null;
  const capturedAt = b.capturedAt ? new Date(b.capturedAt) : new Date();
  const t = capturedAt.getTime();
  if (!Number.isFinite(t)) return null;
  const now = Date.now();
  if (t > now + 2 * 60 * 1000) return null;        // from the future
  if (t < now - 24 * 3600 * 1000) return null;     // older than the retention window
  return {
    latitude,
    longitude,
    accuracy,
    altitude: isNum(b.altitude) ? b.altitude : null,
    speed: isNum(b.speed) && b.speed >= 0 && b.speed <= 120 ? b.speed : null,
    heading: isNum(b.heading) && b.heading >= 0 && b.heading <= 360 ? b.heading : null,
    capturedAt,
  };
}

async function sharingFamily(userId) {
  const share = await LocationShare.findOne({ userId });
  if (!share || !share.sharingEnabled) return { code: 403, error: 'Location sharing is off' };
  const family = await Family.findOne({ _id: share.familyId, memberIds: userId }).select('_id');
  if (!family) return { code: 403, error: 'Not a member of this family' };
  return { family };
}

// Applies the point only if it is NEWER than what is stored. Duplicate key = stale or duplicate.
async function saveLatest(userId, familyId, p) {
  try {
    await LastLocation.findOneAndUpdate(
      { userId, capturedAt: { $lt: p.capturedAt } },
      { $set: {
          familyId, latitude: p.latitude, longitude: p.longitude, accuracy: p.accuracy,
          altitude: p.altitude, speed: p.speed, heading: p.heading,
          capturedAt: p.capturedAt, receivedAt: new Date(),
      } },
      { upsert: true }
    );
    return true;
  } catch (e) {
    if (e && e.code === 11000) return false;
    throw e;
  }
}

const history = (userId, familyId, p) => ({
  userId, familyId, latitude: p.latitude, longitude: p.longitude, accuracy: p.accuracy,
  altitude: p.altitude, speed: p.speed, heading: p.heading, recordedAt: p.capturedAt,
});

function emitLocation(familyId, userId, p) {
  try {
    require('../sockets')().to(`family:${familyId}`).emit('family:location', {
      userId: String(userId), latitude: p.latitude, longitude: p.longitude,
      accuracy: p.accuracy, speed: p.speed, heading: p.heading,
      recordedAt: p.capturedAt.toISOString(),
    });
  } catch (_) { /* sockets not ready: REST still works */ }
}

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
  if (!sharingEnabled) await LastLocation.deleteOne({ userId: req.user._id }); // nothing stale left behind
  try { require('../sockets')().to(`family:${family._id}`).emit('family:sharing', { userId: String(req.user._id), sharing: sharingEnabled }); } catch (_) {}
  res.json({ ok: true, sharingEnabled });
}));

// One position. Refused unless the caller has switched sharing on.
router.post('/', locLimiter, asyncH(async (req, res) => {
  const p = parsePoint(req.body);
  if (!p) return res.status(400).json({ error: 'Invalid location' });
  const ctx = await sharingFamily(req.user._id);
  if (ctx.error) return res.status(ctx.code).json({ error: ctx.error });

  const fresh = await saveLatest(req.user._id, ctx.family._id, p);
  if (fresh) {
    await LocationUpdate.create(history(req.user._id, ctx.family._id, p));
    emitLocation(ctx.family._id, req.user._id, p);
  }
  res.status(201).json({ ok: true, accepted: fresh });
}));

// Positions queued while the phone was offline (oldest first). Only the newest becomes "latest".
router.post('/batch', batchLimiter, asyncH(async (req, res) => {
  const raw = req.body && Array.isArray(req.body.points) ? req.body.points.slice(0, 50) : null;
  if (!raw || raw.length === 0) return res.status(400).json({ error: 'points required' });
  const pts = raw.map(parsePoint).filter(Boolean).sort((a, b) => a.capturedAt - b.capturedAt);
  if (pts.length === 0) return res.status(400).json({ error: 'No valid locations' });
  const ctx = await sharingFamily(req.user._id);
  if (ctx.error) return res.status(ctx.code).json({ error: ctx.error });

  const newest = pts[pts.length - 1];
  const fresh = await saveLatest(req.user._id, ctx.family._id, newest);
  await LocationUpdate.insertMany(pts.map((p) => history(req.user._id, ctx.family._id, p)), { ordered: false });
  if (fresh) emitLocation(ctx.family._id, req.user._id, newest);
  res.status(201).json({ ok: true, stored: pts.length, latestApplied: fresh });
}));

// Latest position of every OTHER member who has sharing switched on. Used on reconnect too.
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
  const ids = shares.map((s) => s.userId);
  const [users, lastRows] = await Promise.all([
    User.find({ _id: { $in: ids }, accountStatus: 'active' }).select('name').lean(),
    LastLocation.find({ userId: { $in: ids }, familyId: family._id }).lean(),
  ]);
  const nameOf = new Map(users.map((u) => [String(u._id), u.name]));
  const lastOf = new Map(lastRows.map((r) => [String(r.userId), r]));

  const locations = [];
  for (const s of shares) {
    const key = String(s.userId);
    if (!nameOf.has(key)) continue;
    let r = lastOf.get(key);
    let at = r && r.capturedAt;
    if (!r) { // older data from before this update
      const old = await LocationUpdate.findOne({ userId: s.userId, familyId: family._id }).sort({ recordedAt: -1 });
      if (!old) continue;
      r = old; at = old.recordedAt;
    }
    locations.push({
      userId: key,
      name: nameOf.get(key),
      location: {
        latitude: r.latitude,
        longitude: r.longitude,
        accuracy: r.accuracy,
        speed: r.speed,
        heading: r.heading,
        recordedAt: at,
        stale: Date.now() - at.getTime() > STALE_MS,
      },
    });
  }
  res.json({ locations });
}));

module.exports = router;