const mongoose = require('mongoose');

const journeySchema = new mongoose.Schema(
  {
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    journeyCode: { type: String, unique: true, sparse: true },
    familyId: { type: mongoose.Schema.Types.ObjectId, ref: 'Family', default: null }, // set when the journey is shared with a family
    shareWithFamily: { type: Boolean, default: false },
    title: { type: String, default: '', trim: true, maxlength: 60 },
    startName: { type: String, default: '', trim: true, maxlength: 200 },
    start: {
      latitude: { type: Number, min: -90, max: 90 },
      longitude: { type: Number, min: -180, max: 180 },
      accuracy: { type: Number },
    },
    destinationName: { type: String, required: true, trim: true, maxlength: 200 },
    destination: {
      latitude: { type: Number, required: true, min: -90, max: 90 },
      longitude: { type: Number, required: true, min: -180, max: 180 },
    },
    startedAt: { type: Date, default: Date.now },
    expectedArrival: { type: Date, required: true },
    endedAt: { type: Date, default: null },
    completedAt: { type: Date, default: null }, // legacy
    status: { type: String, enum: ['active', 'completed', 'missed_checkin', 'cancelled'], default: 'active' },
    // open = the journey is still running. A partial unique index allows only one open journey per user.
    open: { type: Boolean, default: true },
    endReason: { type: String, default: '' },
    sharingEnabled: { type: Boolean, default: false },
    arrivalRadiusMeters: { type: Number, default: 150, min: 50, max: 1000 },
    graceMinutes: { type: Number, default: 15, min: 5, max: 60 },
    lastCheckInAt: { type: Date, default: null },
    overdueNotifiedAt: { type: Date, default: null },
    shareUntil: { type: Date, default: null },
    routeDistanceM: { type: Number, default: null },
    routeDurationS: { type: Number, default: null },
    // Latest position only. Removed when the journey ends.
    lastLocation: {
      latitude: { type: Number },
      longitude: { type: Number },
      accuracy: { type: Number },
      recordedAt: { type: Date },
    },
  },
  { timestamps: true }
);

journeySchema.index({ userId: 1, status: 1 });
journeySchema.index({ userId: 1, startedAt: -1 });
journeySchema.index({ userId: 1 }, { unique: true, partialFilterExpression: { open: true } });

module.exports = mongoose.model('Journey', journeySchema);