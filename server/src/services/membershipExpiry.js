const Subscription = require('../models/Subscription');
const AuditLog = require('../models/AuditLog');

// Capacity already falls back to Free the moment a plan expires (see config/plans.js).
// This sweep only marks old subscription records as expired and logs it. Members and payments are never deleted.
async function sweep() {
  const r = await Subscription.updateMany({ status: 'active', expiryDate: { $lte: new Date() } }, { $set: { status: 'expired' } });
  if (r.modifiedCount) {
    await AuditLog.create({ adminEmail: 'system', adminRole: 'system', action: 'membership.expiry.sweep', targetType: 'system', meta: { expired: r.modifiedCount } });
  }
  return r.modifiedCount || 0;
}
function start() {
  const run = () => sweep().catch((e) => console.error('[membership expiry]', e.message));
  setTimeout(run, 30 * 1000);
  const t = setInterval(run, 60 * 60 * 1000);
  if (t.unref) t.unref();
}
module.exports = { sweep, start };