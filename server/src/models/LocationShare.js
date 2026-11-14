const mongoose = require('mongoose');

const locationShareSchema = new mongoose.Schema(
  {
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, unique: true },
    familyId: { type: mongoose.Schema.Types.ObjectId, ref: 'Family', required: true },
    sharingEnabled: { type: Boolean, default: false },
    authorizedViewerIds: { type: [{ type: mongoose.Schema.Types.ObjectId, ref: 'User' }], default: [] },
  },
  { timestamps: true }
);

locationShareSchema.index({ familyId: 1, sharingEnabled: 1 });

module.exports = mongoose.model('LocationShare', locationShareSchema);
