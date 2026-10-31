require('dotenv').config();

// Read at call time so tests can change process.env.
function cfg() {
  const e = process.env;
  return {
    sid: e.FAMSAFE_TWILIO_ACCOUNT_SID || '',
    token: e.FAMSAFE_TWILIO_AUTH_TOKEN || '',
    verifySid: e.FAMSAFE_TWILIO_VERIFY_SERVICE_SID || '',
    smsFrom: e.FAMSAFE_TWILIO_SMS_FROM || '', // a +number, or a Messaging Service SID starting with MG
    mode: String(e.FAMSAFE_NOTIFY_MODE || 'sandbox').toLowerCase() === 'live' ? 'live' : 'sandbox',
    publicUrl: String(e.FAMSAFE_PUBLIC_URL || '').replace(/\/+$/, ''),
  };
}

module.exports = { cfg };