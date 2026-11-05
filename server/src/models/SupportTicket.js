const mongoose = require('mongoose');

const schema = new mongoose.Schema({
  userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, index: true },
  category: { type: String, enum: ['bug', 'feedback', 'question', 'other'], default: 'other' },
  subject: { type: String, required: true, trim: true, maxlength: 100 },
  message: { type: String, required: true, trim: true, maxlength: 2000 },
  status: { type: String, enum: ['open', 'in_progress', 'resolved', 'closed'], default: 'open' },
  adminReply: { type: String, default: '', maxlength: 1000 },
  repliedAt: { type: Date, default: null },
  repliedByEmail: { type: String, default: '' },
}, { timestamps: true });
schema.index({ status: 1, createdAt: -1 });

module.exports = mongoose.model('SupportTicket', schema);