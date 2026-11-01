const mongoose = require('mongoose');

// Route points. Mongo deletes each row automatically when expiresAt passes (retention window).
const schema = new mongoose.Schema({
  journeyId: { type: mongoose.Schema.Types.ObjectId, ref: 'Journey', required: true },
  userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  latitude: { type: Number, required: true, min: -90, max: 90 },
  longitude: { type: Number, required: true, min: -180, max: 180 },
  accuracy: { type: Number, default: null },
  recordedAt: { type: Date, default: Date.now },
  expiresAt: { type: Date, required: true },
});
schema.index({ journeyId: 1, recordedAt: 1 });
schema.index({ expiresAt: 1 }, { expireAfterSeconds: 0 });

module.exports = mongoose.model('JourneyLocation', schema);