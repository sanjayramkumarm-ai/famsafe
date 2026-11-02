const crypto = require('crypto');
const { JWT_SECRET } = require('../config/env');

const key = () => crypto.createHash('sha256').update('famsafe-family-code:' + String(JWT_SECRET)).digest();

function encrypt(plain) {
  const iv = crypto.randomBytes(12);
  const c = crypto.createCipheriv('aes-256-gcm', key(), iv);
  const enc = Buffer.concat([c.update(String(plain), 'utf8'), c.final()]);
  return [iv, c.getAuthTag(), enc].map((b) => b.toString('base64')).join('.');
}

function decrypt(s) {
  try {
    const [iv, tag, enc] = String(s).split('.').map((x) => Buffer.from(x, 'base64'));
    const d = crypto.createDecipheriv('aes-256-gcm', key(), iv);
    d.setAuthTag(tag);
    return Buffer.concat([d.update(enc), d.final()]).toString('utf8');
  } catch (_) { return null; }
}

module.exports = { encrypt, decrypt };