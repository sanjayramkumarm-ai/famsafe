const mongoose = require('mongoose');
const { LOCATION_TTL_HOURS } = require('../config/env');

const locationUpdateSchema = new mongoose.Schema({
  userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  familyId: { type: mongoose.Schema.Types.ObjectId, ref: 'Family', required: true },
  latitude: { type: Number, required: true, min: -90, max: 90 },
  longitude: { type: Number, required: true, min: -180, max: 180 },
  accuracy: { type: Number, default: null }, // meters
  recordedAt: { type: Date, default: Date.now },
  expiresAt: {
    type: Date,
    required: true,
    default: () => new Date(Date.now() + LOCATION_TTL_HOURS * 3600 * 1000),
  },
});

locationUpdateSchema.index({ userId: 1, recordedAt: -1 });
locationUpdateSchema.index({ familyId: 1, recordedAt: -1 });
locationUpdateSchema.index({ expiresAt: 1 }, { expireAfterSeconds: 0 }); // TTL index

module.exports = mongoose.model('LocationUpdate', locationUpdateSchema);
