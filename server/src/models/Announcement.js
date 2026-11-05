const mongoose = require('mongoose');

const schema = new mongoose.Schema({
  title: { type: String, required: true, trim: true, maxlength: 80 },
  message: { type: String, required: true, trim: true, maxlength: 500 },
  severity: { type: String, enum: ['info', 'warning'], default: 'info' },
  active: { type: Boolean, default: true },
  startsAt: { type: Date, default: Date.now },
  endsAt: { type: Date, default: null },
  createdByEmail: { type: String, default: '' },
}, { timestamps: true });
schema.index({ active: 1, startsAt: 1, endsAt: 1 });

module.exports = mongoose.model('Announcement', schema);