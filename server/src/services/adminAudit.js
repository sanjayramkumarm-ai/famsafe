const AuditLog = require('../models/AuditLog');

// Never throws: an audit-write problem must not crash a request, but it is always logged loudly.
async function audit(req, action, o = {}) {
  try {
    const admin = o.admin || (req && req.admin) || null;
    await AuditLog.create({
      adminId: admin ? admin._id : null,
      adminEmail: admin ? admin.email : String(o.attemptedEmail || '').slice(0, 120),
      adminRole: admin ? admin.role : '',
      action,
      targetType: o.targetType || '',
      targetId: o.targetId ? String(o.targetId) : '',
      result: o.result || 'success',
      reason: String(o.reason || '').slice(0, 500),
      requestId: (req && req.requestId) || '',
      ip: (req && req.ip) || '',
      userAgent: String((req && req.headers && req.headers['user-agent']) || '').slice(0, 200),
      meta: o.meta || {},
    });
  } catch (e) {
    console.error('[audit] FAILED to write audit log:', action, e.message);
  }
}
module.exports = { audit };