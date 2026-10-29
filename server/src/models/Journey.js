const mongoose = require('mongoose');

const journeySchema = new mongoose.Schema(
  {
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    familyId: { type: mongoose.Schema.Types.ObjectId, ref: 'Family', required: true },
    destinationName: { type: String, required: true, trim: true },
    destination: {
      latitude: { type: Number, required: true },
      longitude: { type: Number, required: true },
    },
    expectedArrival: { type: Date, required: true },
    selectedContactIds: [{ type: mongoose.Schema.Types.ObjectId, ref: 'User' }],
    status: { type: String, enum: ['active', 'completed', 'missed_checkin', 'cancelled'], default: 'active' },
    lastCheckInAt: { type: Date, default: null },
    graceMinutes: { type: Number, default: 15 },
    startedAt: { type: Date, default: Date.now },
    completedAt: { type: Date, default: null },
  },
  { timestamps: true }
);

journeySchema.index({ userId: 1, status: 1 });

module.exports = mongoose.model('Journey', journeySchema);
