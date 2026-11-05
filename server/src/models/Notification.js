const mongoose = require('mongoose');

const notificationSchema = new mongoose.Schema(
  {
    recipientId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    type: {
      type: String,
      enum: ['sos', 'sos_ack', 'journey_started', 'journey_completed', 'missed_checkin',
             'place_arrival', 'place_departure', 'invitation', 'sharing_change', 'checkin', 'admin'],
      required: true,
    },
    title: { type: String, required: true },
    message: { type: String, required: true }, // no exact coordinates in text
    relatedEntityId: { type: mongoose.Schema.Types.ObjectId, default: null },
    readAt: { type: Date, default: null },
  },
  { timestamps: true }
);

notificationSchema.index({ recipientId: 1, createdAt: -1 });

module.exports = mongoose.model('Notification', notificationSchema);
