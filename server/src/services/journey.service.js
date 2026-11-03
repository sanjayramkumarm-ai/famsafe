const crypto = require('crypto');
const Journey = require('../models/Journey');
const JourneyLocation = require('../models/JourneyLocation');
const JourneyContact = require('../models/JourneyContact');
const JourneyNotification = require('../models/JourneyNotification');
const TrustedContact = require('../models/TrustedContact');
const User = require('../models/User');
const Family = require('../models/Family');
const Notification = require('../models/Notification');
const sms = require('./sms.provider');
const { cfg } = require('../config/trusted');
const { jcfg } = require('../config/journey');
const { hmac } = require('../utils/fieldCrypto');

const MIN = 60000;
const isNum = (v) => typeof v === 'number' && Number.isFinite(v);
const inRange = (v, lo, hi) => isNum(v) && v >= lo && v <= hi;
const isId = (v) => /^[a-f0-9]{24}$/i.test(String(v));
const clampInt = (v, lo, hi, d) => {
  const n = Number(v);
  return Number.isFinite(n) ? Math.min(hi, Math.max(lo, Math.round(n))) : d;
};
const fail = (status, error, extra = {}) => ({ fail: { status, error, ...extra } });
const nm = (u) => (u && u.name) || 'Someone';

function emitFamily(familyId, event, payload) {
  try { require('../sockets')().to(`family:${familyId}`).emit(event, payload); } catch (_) { /* sockets not ready */ }
}

async function notifyFamily(j, user, type, title, message) {
  if (!j.shareWithFamily || !j.familyId) return;
  const fam = await Family.findById(j.familyId).select('memberIds');
  if (!fam) return;
  const rows = fam.memberIds
    .filter((id) => String(id) !== String(user._id))
    .map((id) => ({ recipientId: id, type, title, message, relatedEntityId: j._id }));
  if (rows.length) await Notification.insertMany(rows).catch(() => {});
}

function distanceM(a, b) {
  const R = 6371000;
  const rad = Math.PI / 180;
  const dLat = (b.latitude - a.latitude) * rad;
  const dLon = (b.longitude - a.longitude) * rad;
  const x = Math.sin(dLat / 2) ** 2 + Math.cos(a.latitude * rad) * Math.cos(b.latitude * rad) * Math.sin(dLon / 2) ** 2;
  return 2 * R * Math.asin(Math.min(1, Math.sqrt(x)));
}

function fmtTime(d) {
  try {
    return new Intl.DateTimeFormat('en-GB', {
      timeZone: jcfg().timezone, day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit', hour12: false, timeZoneName: 'short',
    }).format(d);
  } catch (_) {
    return d.toISOString().slice(0, 16).replace('T', ' ') + ' UTC';
  }
}

function shape(j) {
  const has = (o) => o && o.latitude !== undefined && o.latitude !== null;
  const ll = j.lastLocation;
  return {
    id: String(j._id),
    journeyCode: j.journeyCode || '',
    title: j.title || '',
    status: j.status,
    open: !!j.open,
    startName: j.startName || '',
    start: has(j.start) ? { latitude: j.start.latitude, longitude: j.start.longitude } : null,
    destinationName: j.destinationName,
    destination: has(j.destination) ? { latitude: j.destination.latitude, longitude: j.destination.longitude } : null,
    startedAt: j.startedAt,
    expectedArrival: j.expectedArrival,
    endedAt: j.endedAt || j.completedAt || null,
    sharingEnabled: !!j.sharingEnabled,
    shareWithFamily: !!j.shareWithFamily,
    arrivalRadiusMeters: j.arrivalRadiusMeters || 150,
    graceMinutes: j.graceMinutes || 15,
    lastCheckInAt: j.lastCheckInAt || null,
    overdueNotifiedAt: j.overdueNotifiedAt || null,
    shareUntil: j.shareUntil || null,
    routeDistanceM: isNum(j.routeDistanceM) ? j.routeDistanceM : null,
    routeDurationS: isNum(j.routeDurationS) ? j.routeDurationS : null,
    lastLocation: has(ll)
      ? { latitude: ll.latitude, longitude: ll.longitude, accuracy: isNum(ll.accuracy) ? ll.accuracy : null, recordedAt: ll.recordedAt }
      : null,
  };
}

// Sends (or, in sandbox mode, only records) one SMS and stores the attempt.
async function deliver(j, contact, type, text) {
  const mode = cfg().mode;
  const rec = await JourneyNotification.create({
    journeyId: j._id, userId: j.userId, contactId: contact._id, notificationType: type, channel: 'sms', deliveryStatus: 'queued',
  });
  let status;
  let providerRef = null;
  let errorCode = null;
  try {
    if (mode !== 'live') {
      status = 'sandbox'; // nothing leaves the server
    } else if (!sms.smsConfigured()) {
      status = 'not_configured';
    } else {
      const c = cfg();
      const cb = c.publicUrl ? `${c.publicUrl}/api/webhooks/twilio-sms` : undefined;
      const r = await sms.sendSms(contact.getPhone(), text, cb);
      if (r.ok) { status = 'sent'; providerRef = r.sid || null; } // accepted by the provider, NOT confirmed delivered
      else { status = 'failed'; errorCode = String(r.code || r.status || 'provider_error'); }
    }
  } catch (_) {
    status = 'failed'; errorCode = 'exception';
  }
  rec.deliveryStatus = status; rec.providerRef = providerRef; rec.errorCode = errorCode;
  await rec.save();
  return { contactId: String(contact._id), name: contact.contactName, type, status, confirmedDelivered: false };
}

async function notifyAll(j, type, build, statuses) {
  const jcs = await JourneyContact.find({ journeyId: j._id, sharingStatus: { $in: statuses } });
  if (!jcs.length) return [];
  const contacts = await TrustedContact.find({ _id: { $in: jcs.map((x) => x.contactId) } });
  const byId = new Map(contacts.map((c) => [String(c._id), c]));
  return Promise.all(jcs.map(async (jc) => {
    const c = byId.get(String(jc.contactId));
    if (!c) return { contactId: String(jc.contactId), name: jc.contactName, type, status: 'failed', confirmedDelivered: false };
    return deliver(j, c, type, build(jc));
  }));
}

function baseUrl() {
  const c = cfg();
  return c.publicUrl || (c.mode === 'sandbox' ? `http://localhost:${process.env.PORT || 4000}` : '');
}

async function notOpen(user, id) {
  const ex = await Journey.exists({ _id: id, userId: user._id });
  return ex ? fail(410, 'This journey has already ended', { ended: true }) : fail(404, 'Journey not found');
}

// ---------- start ----------
async function start(user, b) {
  if (b.consent !== true) {
    return fail(400, 'You must agree to share your journey before it can start.', { consentRequired: true });
  }
  const openJ = await Journey.findOne({ userId: user._id, open: true });
  if (openJ) return fail(409, 'You already have an active journey. End or cancel it first.', { duplicate: true, journey: shape(openJ) });

  const destName = String(b.destinationName || '').trim().replace(/\s+/g, ' ');
  if (destName.length < 1 || destName.length > 200) return fail(400, 'Choose a destination');
  const dest = b.destination || {};
  const st = b.start || {};
  if (!inRange(dest.latitude, -90, 90) || !inRange(dest.longitude, -180, 180)) return fail(400, 'Invalid destination coordinates');
  if (!inRange(st.latitude, -90, 90) || !inRange(st.longitude, -180, 180)) return fail(400, 'Your starting location is missing or invalid');
  const exp = new Date(b.expectedArrival);
  const now = Date.now();
  if (Number.isNaN(exp.getTime()) || exp.getTime() < now + MIN) return fail(400, 'Expected arrival must be in the future');
  if (exp.getTime() > now + 24 * 60 * MIN) return fail(400, 'A journey can last at most 24 hours');

  const ids = Array.isArray(b.contactIds) ? [...new Set(b.contactIds.map(String))] : [];
  if (ids.length > 10 || !ids.every(isId)) return fail(400, 'Invalid contact selection');
  let contacts = [];
  if (ids.length) {
    contacts = await TrustedContact.find({ _id: { $in: ids }, userId: user._id, verificationStatus: 'verified' });
    if (contacts.length !== ids.length) return fail(400, 'Only your own verified trusted contacts can be selected');
  }

  let familyId = null;
  if (b.shareWithFamily === true) {
    const fam = await Family.findOne({ memberIds: user._id }).select('_id');
    if (fam) familyId = fam._id;
  }
  const startedAt = new Date();
  const doc = {
    userId: user._id,
    familyId,
    shareWithFamily: !!familyId,
    title: String(b.title || '').trim().slice(0, 60),
    startName: String(b.startName || '').trim().slice(0, 200),
    start: { latitude: st.latitude, longitude: st.longitude, accuracy: inRange(st.accuracy, 0, 1e6) ? st.accuracy : undefined },
    destinationName: destName,
    destination: { latitude: dest.latitude, longitude: dest.longitude },
    startedAt,
    expectedArrival: exp,
    open: true,
    status: 'active',
    sharingEnabled: contacts.length > 0,
    arrivalRadiusMeters: clampInt(b.arrivalRadiusMeters, 50, 1000, 150),
    graceMinutes: clampInt(b.graceMinutes, 5, 60, 15),
    shareUntil: new Date(exp.getTime() + 120 * MIN),
    routeDistanceM: inRange(b.routeDistanceM, 0, 1e8) ? b.routeDistanceM : null,
    routeDurationS: inRange(b.routeDurationS, 0, 1e7) ? b.routeDurationS : null,
    lastLocation: { latitude: st.latitude, longitude: st.longitude, accuracy: inRange(st.accuracy, 0, 1e6) ? st.accuracy : undefined, recordedAt: startedAt },
  };

  // The partial unique index is the real guard against two open journeys.
  let j = null;
  for (let a = 0; a < 3 && !j; a += 1) {
    try {
      j = await Journey.create({ ...doc, journeyCode: 'JRN-' + crypto.randomBytes(4).toString('hex').toUpperCase() });
    } catch (e) {
      if (e && e.code === 11000) {
        const dup = await Journey.findOne({ userId: user._id, open: true });
        if (dup) return fail(409, 'You already have an active journey. End or cancel it first.', { duplicate: true, journey: shape(dup) });
        continue; // journeyCode collision: try another code
      }
      throw e;
    }
  }
  if (!j) throw new Error('Could not create the journey');

  await JourneyLocation.create({
    journeyId: j._id, userId: user._id, latitude: st.latitude, longitude: st.longitude,
    accuracy: inRange(st.accuracy, 0, 1e6) ? st.accuracy : null, recordedAt: startedAt,
    expiresAt: new Date(Date.now() + jcfg().retentionDays * 86400000),
  });

  const base = baseUrl();
  const links = new Map();
  for (const ct of contacts) {
    const token = base ? crypto.randomBytes(24).toString('base64url') : null;
    await JourneyContact.create({
      journeyId: j._id, userId: user._id, contactId: ct._id, contactName: ct.contactName,
      tokenHash: token ? hmac('jshare:' + token) : undefined, sharingStatus: 'active',
    });
    if (token) links.set(String(ct._id), `${base}/j/${token}`);
  }

  const buildStart = (contactId) => {
    const link = links.get(String(contactId));
    return `FamSafe: ${nm(user)} started a journey to ${j.destinationName}. Expected arrival ${fmtTime(j.expectedArrival)}.` +
      (link ? ` Follow (temporary link): ${link}` : '') + ` Ref ${j.journeyCode}`;
  };
  const results = await notifyAll(j, 'journey_started', (jc) => buildStart(jc.contactId), ['active']);
  if (j.shareWithFamily) {
    await notifyFamily(j, user, 'journey_started', `${nm(user)} started a journey`,
      `Heading to ${j.destinationName}. Expected arrival ${fmtTime(j.expectedArrival)}. Follow them live on the Map.`);
    emitFamily(j.familyId, 'family:journey', { event: 'started', userId: String(user._id), journeyId: String(j._id) });
  }

  const out = {
    journey: shape(j),
    contacts: contacts.map((ct) => ({ contactId: String(ct._id), name: ct.contactName, sharingStatus: 'active' })),
    shareLinks: contacts.map((ct) => ({ contactId: String(ct._id), name: ct.contactName, url: links.get(String(ct._id)) || null })),
    results,
    mode: cfg().mode,
  };
  if (cfg().mode === 'sandbox') out.preview = contacts.map((ct) => buildStart(ct._id));
  return out;
}

// ---------- live location ----------
async function updateLocation(user, id, b) {
  if (!inRange(b.latitude, -90, 90) || !inRange(b.longitude, -180, 180)) return fail(400, 'Invalid coordinates');
  const acc = inRange(b.accuracy, 0, 1e6) ? b.accuracy : undefined;
  const now = new Date();
  const prev = await Journey.findOneAndUpdate(
    { _id: id, userId: user._id, open: true },
    { $set: { lastLocation: { latitude: b.latitude, longitude: b.longitude, accuracy: acc, recordedAt: now } } },
    { new: false }
  );
  if (!prev) return notOpen(user, id);
  const last = prev.lastLocation && prev.lastLocation.recordedAt;
  // Store at most one route point per 10 seconds: no unnecessary history.
  if (!last || now.getTime() - last.getTime() >= 10000) {
    await JourneyLocation.create({
      journeyId: prev._id, userId: user._id, latitude: b.latitude, longitude: b.longitude,
      accuracy: acc === undefined ? null : acc, recordedAt: now,
      expiresAt: new Date(Date.now() + jcfg().retentionDays * 86400000),
    });
  }
  if (prev.shareWithFamily && prev.familyId) {
    emitFamily(prev.familyId, 'family:journey', {
      event: 'location', userId: String(user._id), journeyId: String(prev._id),
      latitude: b.latitude, longitude: b.longitude, accuracy: acc === undefined ? null : acc,
      recordedAt: now.toISOString(),
    });
  }
  const d = distanceM({ latitude: b.latitude, longitude: b.longitude }, prev.destination);
  return {
    ok: true,
    distanceToDestinationM: Math.round(d),
    withinArrivalRadius: d <= (prev.arrivalRadiusMeters || 150),
    status: prev.status,
    expectedArrival: prev.expectedArrival,
    shareUntil: prev.shareUntil,
  };
}

// ---------- check-in / extend ----------
async function checkIn(user, id) {
  const prev = await Journey.findOneAndUpdate(
    { _id: id, userId: user._id, open: true }, { $set: { lastCheckInAt: new Date() } }, { new: false }
  );
  if (!prev) return notOpen(user, id);
  let results = [];
  if (prev.status === 'missed_checkin') {
    const upd = await Journey.updateOne({ _id: id, status: 'missed_checkin' }, { $set: { status: 'active' } });
    if (upd.modifiedCount) {
      results = await notifyAll(prev, 'checked_in_safe',
        () => `FamSafe: ${nm(user)} has checked in and confirmed they are safe. Ref ${prev.journeyCode}`, ['active']);
    }
  }
  const fresh = await Journey.findById(id);
  return { ok: true, journey: shape(fresh), results };
}

async function extend(user, id, minutes) {
  const m = Number(minutes);
  if (!Number.isInteger(m) || m < 5 || m > 240) return fail(400, 'Extend by 5 to 240 minutes');
  const j = await Journey.findOne({ _id: id, userId: user._id, open: true });
  if (!j) return notOpen(user, id);
  const next = new Date(Math.max(j.expectedArrival.getTime(), Date.now()) + m * MIN);
  if (next.getTime() > j.startedAt.getTime() + 24 * 60 * MIN) return fail(400, 'A journey can last at most 24 hours in total');
  const wasOverdue = j.status === 'missed_checkin';
  const upd = await Journey.findOneAndUpdate(
    { _id: j._id, open: true },
    { $set: { expectedArrival: next, shareUntil: new Date(next.getTime() + 120 * MIN), status: 'active', overdueNotifiedAt: null } },
    { new: true }
  );
  if (!upd) return notOpen(user, id);
  let results = [];
  if (wasOverdue) {
    results = await notifyAll(upd, 'journey_extended',
      () => `FamSafe: ${nm(user)} extended their journey to ${upd.destinationName}. New expected arrival ${fmtTime(next)}. Ref ${upd.journeyCode}`, ['active']);
  }
  return { ok: true, journey: shape(upd), results };
}

// ---------- end / cancel ----------
async function close(filter, kind, endReason) {
  const j = await Journey.findOneAndUpdate(
    filter,
    { $set: { status: kind, open: false, endedAt: new Date(), sharingEnabled: false, endReason }, $unset: { lastLocation: 1 } },
    { new: true }
  );
  if (!j) return null;
  await JourneyContact.updateMany({ journeyId: j._id, sharingStatus: 'active' }, { $set: { sharingStatus: 'ended' } });
  return j;
}

async function finish(user, id, kind, opts = {}) {
  const j = await close({ _id: id, userId: user._id, open: true }, kind, kind === 'completed' ? 'user_completed' : 'user_cancelled');
  if (!j) return notOpen(user, id);
  let text;
  if (kind === 'cancelled') text = `FamSafe: ${nm(user)} cancelled their journey to ${j.destinationName}. Sharing has stopped. Ref ${j.journeyCode}`;
  else if (opts.arrived) text = `FamSafe: ${nm(user)} has arrived safely at ${j.destinationName}. Sharing has stopped. Ref ${j.journeyCode}`;
  else text = `FamSafe: ${nm(user)} ended their journey to ${j.destinationName}. Sharing has stopped. Ref ${j.journeyCode}`;
  const results = await notifyAll(j, kind === 'completed' ? 'journey_ended' : 'journey_cancelled', () => text, ['ended']);
  if (j.shareWithFamily) {
    const msg = kind === 'cancelled'
      ? `${nm(user)} cancelled their journey to ${j.destinationName}.`
      : (opts.arrived ? `${nm(user)} arrived safely at ${j.destinationName}.` : `${nm(user)} ended their journey to ${j.destinationName}.`);
    await notifyFamily(j, user, 'journey_completed', 'Journey ended', msg);
    emitFamily(j.familyId, 'family:journey', { event: 'ended', userId: String(user._id), journeyId: String(j._id) });
  }
  return { ok: true, journey: shape(j), results, linksRevoked: true };
}

async function revokeSharing(user, id, contactId) {
  const j = await Journey.findOne({ _id: id, userId: user._id, open: true });
  if (!j) return notOpen(user, id);
  const filter = { journeyId: j._id, sharingStatus: 'active' };
  if (contactId !== undefined && contactId !== null && contactId !== '') {
    if (!isId(contactId)) return fail(400, 'Invalid contact id');
    filter.contactId = contactId;
  }
  const r = await JourneyContact.updateMany(filter, { $set: { sharingStatus: 'revoked' } });
  const remaining = await JourneyContact.countDocuments({ journeyId: j._id, sharingStatus: 'active' });
  if (remaining === 0) await Journey.updateOne({ _id: j._id }, { $set: { sharingEnabled: false } });
  return { ok: true, revoked: r.modifiedCount, remaining };
}

// ---------- reading ----------
async function detailOf(j) {
  const [jcs, notes, points] = await Promise.all([
    JourneyContact.find({ journeyId: j._id }),
    JourneyNotification.find({ journeyId: j._id }).sort({ createdAt: 1 }),
    JourneyLocation.countDocuments({ journeyId: j._id }),
  ]);
  const names = new Map(jcs.map((x) => [String(x.contactId), x.contactName]));
  return {
    journey: shape(j),
    contacts: jcs.map((x) => ({ contactId: String(x.contactId), name: x.contactName, sharingStatus: x.sharingStatus })),
    notifications: notes.map((n) => ({
      contactName: names.get(String(n.contactId)) || 'Contact', type: n.notificationType,
      channel: n.channel, status: n.deliveryStatus, at: n.createdAt,
    })),
    pointCount: points,
  };
}

async function detail(user, id) {
  const j = await Journey.findOne({ _id: id, userId: user._id });
  if (!j) return fail(404, 'Journey not found');
  return detailOf(j);
}

async function active(user) {
  const j = await Journey.findOne({ userId: user._id, open: true });
  if (!j) return { journey: null };
  return detailOf(j);
}

async function history(user) {
  const rows = await Journey.find({ userId: user._id, open: { $ne: true } }).sort({ startedAt: -1, _id: -1 }).limit(50);
  return { journeys: rows.map(shape) };
}

// ---------- journeys of other family members (family members only) ----------
async function familyJourneys(user, familyId) {
  const fam = await Family.findOne({ _id: familyId, memberIds: user._id }).select('_id memberIds');
  if (!fam) return fail(403, 'Not a member of this family');
  const rows = await Journey.find({ familyId: fam._id, open: true, shareWithFamily: true, userId: { $ne: user._id } }).limit(20);
  const inFamily = rows.filter((r) => fam.memberIds.some((id) => String(id) === String(r.userId)));
  const users = await User.find({ _id: { $in: inFamily.map((r) => r.userId) }, accountStatus: 'active' }).select('name');
  const names = new Map(users.map((u) => [String(u._id), u.name]));
  return {
    journeys: inFamily
      .filter((r) => names.has(String(r.userId)))
      .map((r) => ({ ...shape(r), userId: String(r.userId), name: names.get(String(r.userId)) })),
  };
}

// ---------- safety timer (runs on the server, once a minute) ----------
async function tick(now = new Date()) {
  const out = { overdue: 0, expired: 0 };
  const cand = await Journey.find({
    open: true, status: 'active', overdueNotifiedAt: null,
    expectedArrival: { $lt: new Date(now.getTime() - 5 * MIN) },
  }).limit(100);
  for (const j of cand) {
    if (j.expectedArrival.getTime() + (j.graceMinutes || 15) * MIN > now.getTime()) continue; // still inside the grace period
    if (j.lastCheckInAt && j.lastCheckInAt.getTime() >= j.expectedArrival.getTime()) continue; // user confirmed safety
    // Atomic claim, so two server processes can never notify twice.
    const claimed = await Journey.findOneAndUpdate(
      { _id: j._id, open: true, status: 'active', overdueNotifiedAt: null },
      { $set: { status: 'missed_checkin', overdueNotifiedAt: now } },
      { new: true }
    );
    if (!claimed) continue;
    const u = await User.findById(claimed.userId).select('name');
    await notifyAll(claimed, 'overdue',
      () => `FamSafe: ${nm(u)} has not yet confirmed arrival at ${claimed.destinationName} (expected ${fmtTime(claimed.expectedArrival)}). ` +
        `This is NOT an emergency alert. Please try to reach them. Ref ${claimed.journeyCode}`, ['active']);
    await notifyFamily(claimed, u || { _id: claimed.userId }, 'missed_checkin', 'Journey overdue',
      `${nm(u)} has not confirmed arrival at ${claimed.destinationName}. Please try to reach them.`);
    out.overdue += 1;
  }
  const stale = await Journey.find({ open: true, startedAt: { $lt: new Date(now.getTime() - 48 * 60 * MIN) } }).limit(100);
  for (const s of stale) {
    const j = await close({ _id: s._id, open: true }, 'cancelled', 'expired');
    if (!j) continue;
    const u = await User.findById(j.userId).select('name');
    await notifyAll(j, 'journey_cancelled',
      () => `FamSafe: ${nm(u)}'s journey to ${j.destinationName} was closed automatically after 48 hours. Sharing has stopped. Ref ${j.journeyCode}`, ['ended']);
    out.expired += 1;
  }
  return out;
}

module.exports = {
  start, updateLocation, checkIn, extend, finish, revokeSharing, detail, active, history, tick, shape, distanceM, fmtTime, familyJourneys,
};