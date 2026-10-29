const mongoose = require('mongoose');

const emergencyAlertSchema = new mongoose.Schema(
  {
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    familyId: { type: mongoose.Schema.Types.ObjectId, ref: 'Family', required: true },
    latitude: { type: Number, default: null },
    longitude: { type: Number, default: null },
    accuracy: { type: Number, default: null },
    status: { type: String, enum: ['active', 'acknowledged', 'resolved', 'cancelled'], default: 'active' },
    acknowledgedBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
    acknowledgedAt: { type: Date, default: null },
    resolvedAt: { type: Date, default: null },
    deliveryReceipts: [{
      recipientId: { type: mongoose.Schema.Types.ObjectId, ref: 'User' },
      deliveredAt: Date, // null until push service confirms
      acknowledgedAt: Date,
    }],
  },
  { timestamps: true }
);

emergencyAlertSchema.index({ familyId: 1, createdAt: -1 });

module.exports = mongoose.model('EmergencyAlert', emergencyAlertSchema);
