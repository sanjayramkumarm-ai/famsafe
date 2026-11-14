const mongoose = require('mongoose');

const paymentSchema = new mongoose.Schema(
  {
    familyId: { type: mongoose.Schema.Types.ObjectId, ref: 'Family', required: true, index: true },
    ownerId: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    razorpayOrderId: { type: String, required: true },
    razorpayPaymentId: { type: String },
    amount: { type: Number, required: true },            // rupees
    amountPaise: { type: Number, required: true },
    currency: { type: String, default: 'INR' },
    status: { type: String, enum: ['created', 'paid', 'failed'], default: 'created' },
    plan: { type: String, enum: ['premium', 'premium_plus'], required: true },
    kind: { type: String, enum: ['new', 'upgrade', 'renew'], default: 'new' },
    failureReason: { type: String },
    paidAt: { type: Date },
    activatedAt: { type: Date },                         // set once the subscription is active
    settledBy: { type: String },                         // 'verify' or 'webhook'
  },
  { timestamps: true }
);

paymentSchema.index({ razorpayOrderId: 1 }, { unique: true });
paymentSchema.index({ razorpayPaymentId: 1 }, { unique: true, sparse: true });
paymentSchema.index({ familyId: 1, createdAt: -1 });

module.exports = mongoose.model('Payment', paymentSchema);