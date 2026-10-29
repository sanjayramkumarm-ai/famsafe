const mongoose = require('mongoose');

const safePlaceSchema = new mongoose.Schema(
  {
    ownerId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    familyId: { type: mongoose.Schema.Types.ObjectId, ref: 'Family', required: true },
    name: { type: String, required: true, trim: true },
    latitude: { type: Number, required: true },
    longitude: { type: Number, required: true },
    radius: { type: Number, required: true, min: 30, max: 1000, default: 150 }, // meters
    notifyOnArrival: { type: Boolean, default: true },
    notifyOnDeparture: { type: Boolean, default: true },
    notifyUserIds: [{ type: mongoose.Schema.Types.ObjectId, ref: 'User' }],
    sharedWithFamily: { type: Boolean, default: false },
    lastNotifiedAt: { type: Date, default: null }, // prevents GPS-jitter repeat alerts
  },
  { timestamps: true }
);

module.exports = mongoose.model('SafePlace', safePlaceSchema);
