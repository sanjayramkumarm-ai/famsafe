const crypto = require('crypto');

let cache = null;
function keys() {
  const base = process.env.FAMSAFE_DATA_KEY || process.env.FAMSAFE_JWT_SECRET || '';
  if (!base) throw new Error('Set FAMSAFE_DATA_KEY (or FAMSAFE_JWT_SECRET) to protect contact data');
  if (cache && cache.base === base) return cache;
  const derive = (info) => Buffer.from(crypto.hkdfSync('sha256', base, 'famsafe-salt', info, 32));
  cache = { base, enc: derive('field-enc'), mac: derive('field-mac') };
  return cache;
}

// AES-256-GCM. Output: v1:iv:tag:ciphertext (all base64)
function encrypt(text) {
  const iv = crypto.randomBytes(12);
  const c = crypto.createCipheriv('aes-256-gcm', keys().enc, iv);
  const ct = Buffer.concat([c.update(String(text), 'utf8'), c.final()]);
  return ['v1', iv.toString('base64'), c.getAuthTag().toString('base64'), ct.toString('base64')].join(':');
}

function decrypt(blob) {
  const [v, iv, tag, ct] = String(blob).split(':');
  if (v !== 'v1') throw new Error('Unknown ciphertext version');
  const d = crypto.createDecipheriv('aes-256-gcm', keys().enc, Buffer.from(iv, 'base64'));
  d.setAuthTag(Buffer.from(tag, 'base64'));
  return Buffer.concat([d.update(Buffer.from(ct, 'base64')), d.final()]).toString('utf8');
}

// Keyed hash: used for duplicate detection and share-link tokens. Not reversible.
function hmac(value) {
  return crypto.createHmac('sha256', keys().mac).update(String(value)).digest('hex');
}

module.exports = { encrypt, decrypt, hmac };