const mongoose = require('mongoose');

const schema = new mongoose.Schema(
  {
    adminId: { type: mongoose.Schema.Types.ObjectId, ref: 'AdminUser', default: null },
    adminEmail: { type: String, default: '' },
    adminRole: { type: String, default: '' },
    action: { type: String, required: true, index: true },
    targetType: { type: String, default: '' },
    targetId: { type: String, default: '' },
    result: { type: String, enum: ['success', 'failure', 'denied'], default: 'success' },
    reason: { type: String, default: '', maxlength: 500 },
    requestId: { type: String, default: '' },
    ip: { type: String, default: '' },
    userAgent: { type: String, default: '' },
    meta: { type: mongoose.Schema.Types.Mixed, default: {} },
    at: { type: Date, default: Date.now, index: true },
  },
  { versionKey: false }
);
schema.index({ adminId: 1, at: -1 });

// Append-only at the application level: no update or delete through this model.
// (For database-level protection, give the app's Mongo user insert+find rights only on this collection.)
const BLOCKED = ['updateOne', 'updateMany', 'replaceOne', 'findOneAndUpdate', 'findOneAndReplace',
  'findOneAndDelete', 'deleteOne', 'deleteMany'];
schema.pre(BLOCKED, function () { throw new Error('Audit log is append-only'); });
schema.pre('deleteOne', { document: true, query: false }, function () { throw new Error('Audit log is append-only'); });
schema.pre('save', function () { if (!this.isNew) throw new Error('Audit log is append-only'); });

module.exports = mongoose.model('AuditLog', schema);