const router = require('express').Router();
const rateLimit = require('express-rate-limit');
const TrustedContact = require('../models/TrustedContact');
const TrustedSettings = require('../models/TrustedSettings');
const sms = require('../services/sms.provider');
const { cfg } = require('../config/trusted');
const { parsePhone } = require('../utils/phone');
const { auth, loadUser } = require('../middleware/auth');
const { asyncH } = require('../utils/asyncHandler');

const REL = TrustedContact.RELATIONSHIPS;
const MAX_CONTACTS = 10;
const OTP_COOLDOWN_MS = 60 * 1000;
const OTP_TTL_MS = 10 * 60 * 1000;
const OTP_WINDOW_MS = 60 * 60 * 1000;
const OTP_MAX_SENDS = 5;
const OTP_MAX_ATTEMPTS = 5;
const isId = (v) => /^[a-f0-9]{24}$/i.test(String(v));

const otpLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: process.env.NODE_ENV === 'test' ? 1000 : 20,
  standardHeaders: true,
  legacyHeaders: false,
  keyGenerator: (req) => String(req.userId || 'anon'),
  message: { error: 'Too many verification requests. Please try again later.' },
});

router.use(auth, loadUser);

async function loadContact(req, res, next) {
  try {
    if (!isId(req.params.id)) return res.status(400).json({ error: 'Invalid contact id' });
    // Always scoped to the signed-in user. Someone else's id looks exactly like a missing one.
    const c = await TrustedContact.findOne({ _id: req.params.id, userId: req.user._id });
    if (!c) return res.status(404).json({ error: 'Contact not found' });
    req.contact = c;
    next();
  } catch (e) { next(e); }
}

function readFields(b, partial) {
  const v = {};
  if (!partial || b.contactName !== undefined) {
    const n = String(b.contactName || '').trim().replace(/\s+/g, ' ');
    if (n.length < 2 || n.length > 60) return { error: 'Contact name must be 2 to 60 characters' };
    v.contactName = n;
  }
  if (!partial || b.relationship !== undefined) {
    if (!REL.includes(b.relationship)) return { error: `Relationship must be one of: ${REL.join(', ')}` };
    v.relationship = b.relationship;
  }
  if (!partial || b.phoneNumber !== undefined) {
    const p = parsePhone(b.phoneNumber, b.countryCode);
    if (!p) return { error: 'Enter a valid mobile number for the selected country' };
    v.phone = p;
  }
  if (b.email !== undefined && b.email !== null && String(b.email).trim() !== '') {
    const e = String(b.email).trim().toLowerCase();
    if (e.length > 120 || !/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(e)) return { error: 'Enter a valid email address' };
    v.email = e;
  } else if (b.email === '' || b.email === null) {
    v.email = '';
  }
  if (b.emergencyPriority !== undefined) {
    const n = Number(b.emergencyPriority);
    if (!Number.isInteger(n) || n < 1 || n > 5) return { error: 'Priority must be a whole number from 1 to 5' };
    v.emergencyPriority = n;
  }
  if (b.receiveSosAlerts !== undefined) {
    if (typeof b.receiveSosAlerts !== 'boolean') return { error: 'receiveSosAlerts must be true or false' };
    v.receiveSosAlerts = b.receiveSosAlerts;
  }
  return { values: v };
}

// ---------- provider status and SOS settings (declared before /:id) ----------
router.get('/provider-status', (req, res) => {
  res.json({ otpConfigured: sms.otpConfigured(), smsConfigured: sms.smsConfigured(), mode: cfg().mode });
});

router.get('/settings', asyncH(async (req, res) => {
  const s = await TrustedSettings.findOne({ userId: req.user._id });
  res.json({ shareLocationInSos: !!(s && s.shareLocationInSos), linkMinutes: s ? s.linkMinutes : 60 });
}));

router.put('/settings', asyncH(async (req, res) => {
  const b = req.body || {};
  const set = {};
  if (b.shareLocationInSos !== undefined) {
    if (typeof b.shareLocationInSos !== 'boolean') return res.status(400).json({ error: 'shareLocationInSos must be true or false' });
    set.shareLocationInSos = b.shareLocationInSos;
  }
  if (b.linkMinutes !== undefined) {
    const n = Number(b.linkMinutes);
    if (!Number.isInteger(n) || n < 15 || n > 720) return res.status(400).json({ error: 'linkMinutes must be 15 to 720' });
    set.linkMinutes = n;
  }
  let s;
  if (Object.keys(set).length) {
    s = await TrustedSettings.findOneAndUpdate({ userId: req.user._id }, { $set: set }, { upsert: true, new: true });
  } else {
    s = await TrustedSettings.findOne({ userId: req.user._id });
  }
  res.json({ shareLocationInSos: !!(s && s.shareLocationInSos), linkMinutes: s ? s.linkMinutes : 60 });
}));

// ---------- CRUD ----------
router.get('/', asyncH(async (req, res) => {
  const rows = await TrustedContact.find({ userId: req.user._id }).sort({ emergencyPriority: 1, createdAt: 1 });
  res.json({ contacts: rows.map((c) => c.toApi(false)), maxContacts: MAX_CONTACTS });
}));

router.post('/', asyncH(async (req, res) => {
  const { error, values: v } = readFields(req.body || {}, false);
  if (error) return res.status(400).json({ error });
  const count = await TrustedContact.countDocuments({ userId: req.user._id });
  if (count >= MAX_CONTACTS) return res.status(409).json({ error: `You can have up to ${MAX_CONTACTS} trusted contacts` });
  const hash = TrustedContact.hashPhone(v.phone.e164);
  if (await TrustedContact.exists({ userId: req.user._id, phoneHash: hash })) {
    return res.status(409).json({ error: 'This number is already in your trusted contacts' });
  }
  const c = new TrustedContact({
    userId: req.user._id,
    contactName: v.contactName,
    relationship: v.relationship,
    email: v.email || '',
    emergencyPriority: v.emergencyPriority !== undefined ? v.emergencyPriority : Math.min(count + 1, 5),
    receiveSosAlerts: v.receiveSosAlerts !== undefined ? v.receiveSosAlerts : true,
  });
  c.setPhone(v.phone.e164, v.phone.country);
  try {
    await c.save();
  } catch (e) {
    if (e && e.code === 11000) return res.status(409).json({ error: 'This number is already in your trusted contacts' });
    throw e;
  }
  res.status(201).json({ contact: c.toApi(true) });
}));

router.get('/:id', loadContact, (req, res) => res.json({ contact: req.contact.toApi(true) }));

// verificationStatus is deliberately NOT editable here. Only a successful OTP check can set it.
router.patch('/:id', loadContact, asyncH(async (req, res) => {
  const c = req.contact;
  const { error, values: v } = readFields(req.body || {}, true);
  if (error) return res.status(400).json({ error });
  if (v.phone) {
    const hash = TrustedContact.hashPhone(v.phone.e164);
    if (hash !== c.phoneHash) {
      if (await TrustedContact.exists({ userId: req.user._id, phoneHash: hash, _id: { $ne: c._id } })) {
        return res.status(409).json({ error: 'This number is already in your trusted contacts' });
      }
      c.setPhone(v.phone.e164, v.phone.country);
      c.resetVerification(); // a new number must be verified again
    }
  }
  ['contactName', 'relationship', 'email', 'emergencyPriority', 'receiveSosAlerts'].forEach((k) => {
    if (v[k] !== undefined) c[k] = v[k];
  });
  try {
    await c.save();
  } catch (e) {
    if (e && e.code === 11000) return res.status(409).json({ error: 'This number is already in your trusted contacts' });
    throw e;
  }
  res.json({ contact: c.toApi(true) });
}));

router.delete('/:id', loadContact, asyncH(async (req, res) => {
  await TrustedContact.deleteOne({ _id: req.contact._id, userId: req.user._id });
  res.json({ ok: true });
}));

// ---------- phone verification ----------
router.post('/:id/otp/send', otpLimiter, loadContact, asyncH(async (req, res) => {
  const c = req.contact;
  if (!sms.otpConfigured()) {
    return res.status(503).json({ error: 'Phone verification is not set up on the server yet.', setupRequired: true });
  }
  if (c.verificationStatus === 'verified') return res.status(409).json({ error: 'This number is already verified' });

  const now = Date.now();
  const since = c.otpSentAt ? now - c.otpSentAt.getTime() : Infinity;
  if (since < OTP_COOLDOWN_MS) {
    const wait = Math.ceil((OTP_COOLDOWN_MS - since) / 1000);
    return res.status(429).json({ error: `Please wait ${wait} seconds before requesting another code`, retryAfterSeconds: wait });
  }
  let windowStart = c.otpWindowStart ? c.otpWindowStart.getTime() : 0;
  let count = c.otpSendCount || 0;
  if (!windowStart || now - windowStart > OTP_WINDOW_MS) { windowStart = now; count = 0; }
  if (count >= OTP_MAX_SENDS) {
    return res.status(429).json({ error: 'Too many codes requested. Please try again in an hour.' });
  }

  const r = await sms.startVerification(c.getPhone());
  if (!r.ok) {
    if (r.status === 400) return res.status(422).json({ error: 'The SMS provider rejected this phone number' });
    if (r.status === 429) return res.status(429).json({ error: 'Too many codes requested for this number. Try again later.' });
    return res.status(502).json({ error: 'Could not send the code. Please try again shortly.' });
  }
  c.otpSentAt = new Date(now);
  c.otpExpiresAt = new Date(now + OTP_TTL_MS);
  c.otpWindowStart = new Date(windowStart);
  c.otpSendCount = count + 1;
  c.otpAttempts = 0;
  c.verificationStatus = 'pending';
  await c.save();
  res.json({ ok: true, expiresAt: c.otpExpiresAt, resendAfterSeconds: OTP_COOLDOWN_MS / 1000 });
}));

router.post('/:id/otp/verify', otpLimiter, loadContact, asyncH(async (req, res) => {
  const c = req.contact;
  if (!sms.otpConfigured()) {
    return res.status(503).json({ error: 'Phone verification is not set up on the server yet.', setupRequired: true });
  }
  const code = String((req.body && req.body.code) || '').trim();
  if (!/^\d{4,8}$/.test(code)) return res.status(400).json({ error: 'Enter the numeric code from the SMS' });
  if (c.verificationStatus === 'verified') return res.status(409).json({ error: 'This number is already verified' });
  if (!c.otpExpiresAt) return res.status(410).json({ error: 'Request a code first' });
  if (c.otpExpiresAt.getTime() <= Date.now()) return res.status(410).json({ error: 'This code has expired. Request a new one.' });

  // Count the attempt BEFORE asking the provider, atomically.
  const upd = await TrustedContact.findOneAndUpdate(
    { _id: c._id, userId: req.user._id }, { $inc: { otpAttempts: 1 } }, { new: true }
  );
  if (upd.otpAttempts > OTP_MAX_ATTEMPTS) {
    return res.status(429).json({ error: 'Too many incorrect attempts. Request a new code.' });
  }
  const r = await sms.checkVerification(c.getPhone(), code);
  if (r.notFound) return res.status(410).json({ error: 'This code has expired. Request a new one.' });
  if (!r.ok) return res.status(502).json({ error: 'Could not check the code. Please try again shortly.' });
  if (!r.approved) {
    const left = OTP_MAX_ATTEMPTS - upd.otpAttempts;
    return res.status(400).json({
      error: left > 0 ? `Incorrect code. ${left} attempt${left === 1 ? '' : 's'} left.` : 'Incorrect code. Request a new code.',
      attemptsLeft: Math.max(0, left),
    });
  }
  await TrustedContact.updateOne(
    { _id: c._id, userId: req.user._id },
    {
      $set: { verificationStatus: 'verified', verifiedAt: new Date(), otpSendCount: 0, otpAttempts: 0 },
      $unset: { otpSentAt: 1, otpExpiresAt: 1, otpWindowStart: 1 },
    }
  );
  const fresh = await TrustedContact.findById(c._id);
  res.json({ ok: true, contact: fresh.toApi(true) });
}));

module.exports = router;