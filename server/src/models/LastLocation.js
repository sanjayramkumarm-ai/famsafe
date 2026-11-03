const mongoose = require('mongoose');

const schema = new mongoose.Schema({
  userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, unique: true },
  familyId: { type: mongoose.Schema.Types.ObjectId, ref: 'Family', required: true },
  latitude: { type: Number, required: true, min: -90, max: 90 },
  longitude: { type: Number, required: true, min: -180, max: 180 },
  accuracy: { type: Number, default: null },
  altitude: { type: Number, default: null },
  speed: { type: Number, default: null },
  heading: { type: Number, default: null },
  capturedAt: { type: Date, required: true }, // phone's GPS timestamp
  receivedAt: { type: Date, default: Date.now },
});
schema.index({ familyId: 1 });

module.exports = mongoose.model('LastLocation', schema);