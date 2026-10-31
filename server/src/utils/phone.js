const { parsePhoneNumberFromString } = require('libphonenumber-js/max');

const MOBILE_OK = new Set(['MOBILE', 'FIXED_LINE_OR_MOBILE']);

// Returns { e164, country } or null if the number is not a valid mobile number.
function parsePhone(raw, country) {
  try {
    const iso = String(country || 'IN').toUpperCase();
    const p = parsePhoneNumberFromString(String(raw || '').trim(), iso);
    if (!p || !p.isValid()) return null;
    const type = p.getType();
    if (type && !MOBILE_OK.has(type)) return null;
    return { e164: p.number, country: p.country || iso };
  } catch (_) {
    return null;
  }
}

module.exports = { parsePhone };