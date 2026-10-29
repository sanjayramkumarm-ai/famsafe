const mongoose = require('mongoose');

const checkInSchema = new mongoose.Schema(
  {
    userId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    familyId: { type: mongoose.Schema.Types.ObjectId, ref: 'Family', required: true },
    status: { type: String, enum: ['safe', 'reached', 'travelling', 'need_help'], required: true },
    message: { type: String, trim: true, maxlength: 200, default: '' },
  },
  { timestamps: true }
);

checkInSchema.index({ familyId: 1, createdAt: -1 });

module.exports = mongoose.model('CheckIn', checkInSchema);
