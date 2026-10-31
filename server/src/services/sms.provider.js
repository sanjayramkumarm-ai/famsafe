const crypto = require('crypto');
const { cfg } = require('../config/trusted');

const basic = (c) => 'Basic ' + Buffer.from(`${c.sid}:${c.token}`).toString('base64');

function otpConfigured() { const c = cfg(); return !!(c.sid && c.token && c.verifySid); }
function smsConfigured() { const c = cfg(); return !!(c.sid && c.token && c.smsFrom); }

async function post(url, params, c) {
  const res = await fetch(url, {
    method: 'POST',
    headers: { Authorization: basic(c), 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams(params).toString(),
    signal: AbortSignal.timeout(10000),
  });
  let body = {};
  try { body = await res.json(); } catch (_) { /* non-JSON body */ }
  return { ok: res.ok, status: res.status, body };
}

// Twilio Verify generates, sends, expires and checks the code. We never see or store it.
async function startVerification(phone) {
  const c = cfg();
  try {
    const r = await post(`https://verify.twilio.com/v2/Services/${c.verifySid}/Verifications`, { To: phone, Channel: 'sms' }, c);
    return { ok: r.ok, status: r.status };
  } catch (_) { return { ok: false, status: 0 }; }
}

async function checkVerification(phone, code) {
  const c = cfg();
  try {
    const r = await post(`https://verify.twilio.com/v2/Services/${c.verifySid}/VerificationCheck`, { To: phone, Code: code }, c);
    if (r.status === 404) return { ok: false, notFound: true };
    if (!r.ok) return { ok: false, status: r.status };
    return { ok: true, approved: r.body.status === 'approved' && r.body.valid !== false };
  } catch (_) { return { ok: false, status: 0 }; }
}

async function sendSms(phone, text, callbackUrl) {
  const c = cfg();
  const params = { To: phone, Body: text };
  if (/^MG/.test(c.smsFrom)) params.MessagingServiceSid = c.smsFrom; else params.From = c.smsFrom;
  if (callbackUrl) params.StatusCallback = callbackUrl;
  try {
    const r = await post(`https://api.twilio.com/2010-04-01/Accounts/${c.sid}/Messages.json`, params, c);
    return r.ok ? { ok: true, sid: r.body.sid, status: r.body.status } : { ok: false, status: r.status, code: r.body.code };
  } catch (_) { return { ok: false, status: 0, code: 'network' }; }
}

// Twilio webhook signature check (HMAC-SHA1 of URL + sorted params, base64).
function verifySignature(url, params, signature) {
  const c = cfg();
  if (!c.token) return false;
  const data = Object.keys(params || {}).sort().reduce((acc, k) => acc + k + params[k], url);
  const expected = crypto.createHmac('sha1', c.token).update(Buffer.from(data, 'utf8')).digest('base64');
  const a = Buffer.from(expected);
  const b = Buffer.from(String(signature || ''));
  return a.length === b.length && crypto.timingSafeEqual(a, b);
}

module.exports = { otpConfigured, smsConfigured, startVerification, checkVerification, sendSms, verifySignature };