const mongoose = require('mongoose');

const subscriptionSchema = new mongoose.Schema(
  {
    familyId: { type: mongoose.Schema.Types.ObjectId, ref: 'Family', required: true },
    ownerId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    plan: { type: String, enum: ['premium', 'premium_plus'], required: true },
    amount: { type: Number, required: true },            // rupees
    maxMembers: { type: Number, required: true },
    status: { type: String, enum: ['active', 'expired', 'superseded'], default: 'active' },
    startDate: { type: Date, required: true },
    expiryDate: { type: Date, required: true },
    paymentId: { type: String, required: true },         // Razorpay payment id
    remind7At: { type: Date, default: null },            // used by the reminder job (Phase 7)
    remind1At: { type: Date, default: null },
    source: { type: String, enum: ["razorpay", "admin"], default: "razorpay" },
    grantedBy: { type: mongoose.Schema.Types.ObjectId, ref: "AdminUser", default: null },
  },
  { timestamps: true }
);

subscriptionSchema.index({ paymentId: 1 }, { unique: true }); // one subscription per payment, ever
subscriptionSchema.index({ familyId: 1, status: 1, expiryDate: -1 });
subscriptionSchema.index({ status: 1, expiryDate: 1 });

module.exports = mongoose.model('Subscription', subscriptionSchema);