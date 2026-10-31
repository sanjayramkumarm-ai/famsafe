const crypto = require('crypto');
const TrustedContact = require('../models/TrustedContact');
const TrustedSettings = require('../models/TrustedSettings');
const TrustedAlert = require('../models/TrustedAlert');
const NotificationRecord = require('../models/NotificationRecord');
const SosLocation = require('../models/SosLocation');
const SosAudit = require('../models/SosAudit');
const sms = require('./sms.provider');
const { cfg } = require('../config/trusted');
const { hmac } = require('../utils/fieldCrypto');

const inRange = (v, lo, hi) => typeof v === 'number' && Number.isFinite(v) && v >= lo && v <= hi;

async function audit(userId, alertId, action, meta = {}) {
  try { await SosAudit.create({ userId, alertId, action, meta }); } catch (_) { /* never block an emergency on logging */ }
}

function shape(a) {
  const sharingActive = a.status === 'active' && !!a.shareTokenHash && !a.shareRevokedAt &&
    !!a.shareExpiresAt && a.shareExpiresAt.getTime() > Date.now();
  return {
    id: String(a._id), alertCode: a.alertCode, status: a.status, mode: a.mode,
    createdAt: a.createdAt, cancelledAt: a.cancelledAt, resolvedAt: a.resolvedAt,
    locationAvailable: !!a.locationAvailable,
    sharing: { active: sharingActive, expiresAt: a.shareExpiresAt },
  };
}

// Sends (or, in sandbox mode, only records) one SMS and stores the attempt.
async function deliver({ alert, contact, text, kind, mode, c }) {
  const rec = await NotificationRecord.create({
    alertId: alert._id, contactId: contact._id, userId: alert.userId,
    channel: 'sms', kind, status: 'queued', attemptedAt: new Date(),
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
      const cb = c.publicUrl ? `${c.publicUrl}/api/webhooks/twilio-sms` : undefined;
      const r = await sms.sendSms(contact.getPhone(), text, cb);
      if (r.ok) { status = 'sent'; providerRef = r.sid || null; } // accepted by the provider, NOT confirmed delivered
      else { status = 'failed'; errorCode = String(r.code || r.status || 'provider_error'); }
    }
  } catch (_) {
    status = 'failed'; errorCode = 'exception';
  }
  rec.status = status; rec.providerRef = providerRef; rec.errorCode = errorCode;
  await rec.save();
  return {
    contactId: String(contact._id), name: contact.contactName, priority: contact.emergencyPriority,
    channel: 'sms', status, confirmedDelivered: false,
  };
}

async function dispatch(user, body) {
  const existing = await TrustedAlert.findOne({ userId: user._id, status: 'active' });
  if (existing) return { duplicate: true, alert: shape(existing) };

  const hasCoords = inRange(body.latitude, -90, 90) && inRange(body.longitude, -180, 180);
  const settings = await TrustedSettings.findOne({ userId: user._id });
  const wantShare = !!(settings && settings.shareLocationInSos) && hasCoords;

  // Only verified contacts with SOS alerts switched on, highest priority first.
  const contacts = await TrustedContact.find({
    userId: user._id, verificationStatus: 'verified', receiveSosAlerts: true,
  }).sort({ emergencyPriority: 1, createdAt: 1 });
  if (!contacts.length) return { noRecipients: true, results: [], alert: null };

  const c = cfg();
  const mode = c.mode;
  const base = c.publicUrl || (mode === 'sandbox' ? `http://localhost:${process.env.PORT || 4000}` : '');
  const token = wantShare && base ? crypto.randomBytes(24).toString('base64url') : null;
  const minutes = Math.min(720, Math.max(15, (settings && settings.linkMinutes) || 60));

  const alertDoc = { userId: user._id, mode, shareLocation: !!token, locationAvailable: hasCoords };
  if (token) {
    alertDoc.shareTokenHash = hmac('share:' + token);
    alertDoc.shareExpiresAt = new Date(Date.now() + minutes * 60000);
  }

  // The partial unique index makes this the single point that prevents duplicate active alerts.
  let alert = null;
  for (let attempt = 0; attempt < 3 && !alert; attempt += 1) {
    try {
      alert = await TrustedAlert.create({ ...alertDoc, alertCode: 'SOS-' + crypto.randomBytes(4).toString('hex').toUpperCase() });
    } catch (e) {
      if (e && e.code === 11000) {
        const dup = await TrustedAlert.findOne({ userId: user._id, status: 'active' });
        if (dup) return { duplicate: true, alert: shape(dup) };
        continue; // alertCode collision: try another code
      }
      throw e;
    }
  }
  if (!alert) throw new Error('Could not create the alert');

  if (token) {
    await SosLocation.create({
      alertId: alert._id, userId: user._id, latitude: body.latitude, longitude: body.longitude,
      accuracy: inRange(body.accuracy, 0, 1e6) ? body.accuracy : null, expiresAt: alert.shareExpiresAt,
    });
  }

  const link = token ? `${base}/s/${token}` : null;
  const when = new Date().toISOString().slice(0, 16).replace('T', ' ') + ' UTC';
  const text = `FamSafe SOS: ${user.name} needs help (${when}).` +
    (link ? ` Live location (temporary link): ${link}` : ' No location available.') +
    ` Try to reach them or call local emergency services. Ref ${alert.alertCode}`;

  const results = await Promise.all(contacts.map((contact) => deliver({ alert, contact, text, kind: 'alert', mode, c })));
  await audit(user._id, alert._id, 'sos_created', {
    mode, recipients: contacts.length, locationAvailable: hasCoords, locationShared: !!token,
    statuses: results.map((r) => r.status),
  });

  const out = {
    noRecipients: false,
    alert: shape(alert),
    results,
    locationRequested: wantShare,
    locationLinkIncluded: !!link,
    linkExpiresAt: alert.shareExpiresAt,
  };
  if (mode === 'sandbox') out.preview = text; // so you can test the link without sending anything
  return out;
}

// kind: 'cancelled' (sent by mistake) or 'resolved' (user is safe). Both keep the record forever.
async function finish(user, alertId, kind) {
  const now = new Date();
  const set = { status: kind, shareRevokedAt: now };
  set[kind === 'cancelled' ? 'cancelledAt' : 'resolvedAt'] = now;
  const alert = await TrustedAlert.findOneAndUpdate(
    { _id: alertId, userId: user._id, status: 'active' }, { $set: set }, { new: true }
  );
  if (!alert) {
    const exists = await TrustedAlert.exists({ _id: alertId, userId: user._id });
    return exists ? { notActive: true } : { notFound: true };
  }
  await SosLocation.deleteOne({ alertId: alert._id }); // access revoked, coordinates removed
  await audit(user._id, alert._id, kind === 'cancelled' ? 'sos_cancelled' : 'sos_resolved');

  const c = cfg();
  const recs = await NotificationRecord.find({
    alertId: alert._id, kind: 'alert', status: { $in: ['sent', 'delivered', 'sandbox'] },
  });
  const contacts = await TrustedContact.find({ _id: { $in: recs.map((r) => r.contactId) } });
  const text = kind === 'cancelled'
    ? `FamSafe: ${user.name} cancelled the SOS alert. Ref ${alert.alertCode}`
    : `FamSafe: ${user.name} says they are safe and ended the SOS alert. Ref ${alert.alertCode}`;
  const results = await Promise.all(contacts.map((contact) => deliver({ alert, contact, text, kind: 'cancel', mode: alert.mode, c })));
  return { ok: true, results };
}
const cancel = (user, alertId) => finish(user, alertId, 'cancelled');
const resolve = (user, alertId) => finish(user, alertId, 'resolved');

async function updateLocation(user, alertId, body) {
  const lat = body.latitude;
  const lng = body.longitude;
  if (!inRange(lat, -90, 90) || !inRange(lng, -180, 180)) return { invalid: true };
  const alert = await TrustedAlert.findOne({ _id: alertId, userId: user._id });
  if (!alert) return { notFound: true };
  if (!shape(alert).sharing.active) return { ended: true };
  await SosLocation.findOneAndUpdate(
    { alertId: alert._id },
    { $set: {
      userId: user._id, latitude: lat, longitude: lng,
      accuracy: inRange(body.accuracy, 0, 1e6) ? body.accuracy : null,
      recordedAt: new Date(), expiresAt: alert.shareExpiresAt,
    } },
    { upsert: true }
  );
  return { ok: true, expiresAt: alert.shareExpiresAt };
}

async function stopSharing(user, alertId) {
  const alert = await TrustedAlert.findOneAndUpdate(
    { _id: alertId, userId: user._id, status: 'active', shareRevokedAt: null, shareTokenHash: { $ne: null } },
    { $set: { shareRevokedAt: new Date() } }, { new: true }
  );
  if (!alert) {
    const exists = await TrustedAlert.exists({ _id: alertId, userId: user._id });
    return exists ? { notSharing: true } : { notFound: true };
  }
  await SosLocation.deleteOne({ alertId: alert._id });
  await audit(user._id, alert._id, 'sharing_stopped');
  return { ok: true, alert: shape(alert) };
}

async function detail(alert) {
  const recs = await NotificationRecord.find({ alertId: alert._id })
    .sort({ attemptedAt: 1, _id: 1 }).populate('contactId', 'contactName emergencyPriority');
  return {
    alert: shape(alert),
    notifications: recs.map((r) => ({
      contactName: r.contactId ? r.contactId.contactName : 'Deleted contact',
      priority: r.contactId ? r.contactId.emergencyPriority : null,
      channel: r.channel, kind: r.kind, status: r.status, attemptedAt: r.attemptedAt,
    })),
  };
}

async function active(user) {
  const a = await TrustedAlert.findOne({ userId: user._id, status: 'active' });
  return a ? detail(a) : { alert: null, notifications: [] };
}

async function history(user) {
  const rows = await TrustedAlert.find({ userId: user._id }).sort({ createdAt: -1 }).limit(10);
  return rows.map(shape);
}

module.exports = { dispatch, cancel, resolve, updateLocation, stopSharing, detail, active, history, shape };