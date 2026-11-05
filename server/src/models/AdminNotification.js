const mongoose = require('mongoose');
const schema = new mongoose.Schema({
  title: { type: String, required: true, maxlength: 80 },
  message: { type: String, required: true, maxlength: 300 },
  audience: { type: String, enum: ['all', 'user'], required: true },
  recipientEmail: { type: String, default: '' },
  recipientCount: { type: Number, default: 0 },
  sentByEmail: { type: String, default: '' },
}, { timestamps: true });
module.exports = mongoose.model('AdminNotification', schema);