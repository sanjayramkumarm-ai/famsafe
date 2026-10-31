const crypto = require('crypto');
const TrustedContact = require('../models/TrustedContact');
const TrustedSettings = require('../models/TrustedSettings');
const TrustedAlert = require('../models/TrustedAlert');
const NotificationRecord = require('../models/NotificationRecord');
const sms = require('./sms.provider');
const { cfg } = require('../config/trusted');
const { hmac } = require('../utils/fieldCrypto');

const inRange = (v, lo, hi) => typeof v === 'number' && Number.isFinite(v) && v >= lo && v <= hi;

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

  const alertDoc = {
    userId: user._id, alertCode: 'SOS-' + crypto.randomBytes(4).toString('hex').toUpperCase(),
    mode, shareLocation: !!token,
  };
  if (token) {
    alertDoc.latitude = body.latitude; alertDoc.longitude = body.longitude;
    alertDoc.accuracy = inRange(body.accuracy, 0, 1e6) ? body.accuracy : null;
    alertDoc.shareTokenHash = hmac('share:' + token);
    alertDoc.shareExpiresAt = new Date(Date.now() + minutes * 60000);
  }
  const alert = await TrustedAlert.create(alertDoc);

  const link = token ? `${base}/s/${token}` : null;
  const text = `FamSafe SOS: ${user.name} needs help.` +
    (link ? ` Location (temporary link): ${link}` : '') + ` Ref ${alert.alertCode}`;

  const results = await Promise.all(contacts.map((contact) => deliver({ alert, contact, text, kind: 'alert', mode, c })));

  const out = {
    noRecipients: false,
    alert: { id: String(alert._id), alertCode: alert.alertCode, status: alert.status, mode },
    results,
    locationRequested: wantShare,
    locationLinkIncluded: !!link,
    linkExpiresAt: alert.shareExpiresAt,
  };
  if (mode === 'sandbox') out.preview = text; // so you can test the link without sending anything
  return out;
}

async function cancel(user, alertId) {
  const alert = await TrustedAlert.findOne({ _id: alertId, userId: user._id });
  if (!alert) return { notFound: true };
  if (alert.status !== 'active') return { notActive: true };
  alert.status = 'cancelled';
  alert.cancelledAt = new Date();
  alert.shareRevokedAt = new Date(); // the link stops working immediately
  await alert.save();

  const c = cfg();
  const recs = await NotificationRecord.find({
    alertId: alert._id, kind: 'alert', status: { $in: ['sent', 'delivered', 'sandbox'] },
  });
  const contacts = await TrustedContact.find({ _id: { $in: recs.map((r) => r.contactId) } });
  const text = `FamSafe: ${user.name} cancelled the SOS alert. Ref ${alert.alertCode}`;
  const results = await Promise.all(contacts.map((contact) => deliver({ alert, contact, text, kind: 'cancel', mode: alert.mode, c })));
  return { ok: true, results };
}

module.exports = { dispatch, cancel };