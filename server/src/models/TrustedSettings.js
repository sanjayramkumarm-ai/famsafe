const mongoose = require('mongoose');

const schema = new mongoose.Schema(
  {
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, unique: true },
    // Consent: only when true does an SOS include a temporary location link.
    shareLocationInSos: { type: Boolean, default: false },
    linkMinutes: { type: Number, default: 60, min: 15, max: 720 },
  },
  { timestamps: true }
);

module.exports = mongoose.model('TrustedSettings', schema);