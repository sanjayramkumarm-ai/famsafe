const router = require('express').Router();
const rateLimit = require('express-rate-limit');
const Payment = require('../models/Payment');
const { auth, loadUser } = require('../middleware/auth');
const { asyncH } = require('../utils/asyncHandler');
const billing = require('../services/billing.service');

const limiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: process.env.NODE_ENV === 'test' ? 1000 : 30,
  standardHeaders: true, legacyHeaders: false,
  keyGenerator: (req) => String(req.userId || 'anon'),
  message: { error: 'Too many payment attempts. Please try again later.' },
});

// Razorpay calls this itself, so there is no login. The HMAC signature is the authentication.
router.post('/webhook', asyncH(async (req, res) => {
  if (!billing.checkWebhookSignature(req.rawBody, req.get('x-razorpay-signature'))) {
    return res.status(400).json({ error: 'Invalid signature' });
  }
  const ev = req.body || {};
  const pay = ev.payload && ev.payload.payment && ev.payload.payment.entity;
  const ord = ev.payload && ev.payload.order && ev.payload.order.entity;
  const orderId = (pay && pay.order_id) || (ord && ord.id);
  try {
    if ((ev.event === 'payment.captured' || ev.event === 'order.paid') && orderId && pay && pay.status === 'captured') {
      const p = await Payment.findOne({ razorpayOrderId: orderId });
      if (p && Number(pay.amount) === p.amountPaise && pay.currency === p.currency) {
        await billing.settle(orderId, pay.id, 'webhook');
      }
    } else if (ev.event === 'payment.failed' && orderId) {
      await billing.markFailed(orderId, (pay && pay.error_description) || 'payment_failed');
    }
  } catch (e) {
    console.error('payment webhook:', e.message);
    return res.status(500).json({ error: 'Temporary error, please retry' }); // Razorpay retries
  }
  res.json({ ok: true });
}));

router.use(auth, loadUser);

router.get('/plans', (req, res) => res.json({ plans: billing.publicPlans() }));

router.post('/create-order', limiter, asyncH(async (req, res) => {
  const plan = String((req.body && req.body.plan) || '');
  res.status(201).json(await billing.createOrder(req.user, plan));
}));

router.post('/verify', limiter, asyncH(async (req, res) => {
  const b = req.body || {};
  const orderId = b.razorpay_order_id, paymentId = b.razorpay_payment_id, sig = b.razorpay_signature;
  if (![orderId, paymentId, sig].every((v) => typeof v === 'string' && v.length > 5 && v.length < 120)) {
    return res.status(400).json({ error: 'Missing payment details' });
  }
  const Payment_ = await Payment.findOne({ razorpayOrderId: orderId, ownerId: req.user._id });
  if (!Payment_) return res.status(404).json({ error: 'Order not found' });
  if (!billing.checkCheckoutSignature(orderId, paymentId, sig)) {
    await billing.markFailed(orderId, 'invalid_signature', req.user._id);
    return res.status(400).json({ error: 'Payment verification failed' });
  }
  const st = await billing.confirmPaid(Payment_, paymentId);
  if (st !== 'captured') return res.status(402).json({ error: 'Payment was not completed', paymentStatus: st });
  const { duplicate } = await billing.settle(orderId, paymentId, 'verify');
  const family = await billing.familyForPurchase(req.user);
  res.json({ ok: true, duplicate, subscription: billing.view(family, req.user._id) });
}));

// The app reports a cancelled or failed checkout so it shows up in history. It never activates anything.
router.post('/failed', asyncH(async (req, res) => {
  const orderId = String((req.body && req.body.razorpay_order_id) || '');
  if (orderId) await billing.markFailed(orderId, (req.body && req.body.reason) || 'cancelled', req.user._id);
  res.json({ ok: true });
}));

router.get('/history', asyncH(async (req, res) => {
  const family = await billing.familyForPurchase(req.user);
  const rows = await Payment.find({ familyId: family._id, status: { $in: ['paid', 'failed'] } })
    .sort({ createdAt: -1 }).limit(50)
    .select('razorpayOrderId razorpayPaymentId amount currency status plan kind failureReason paidAt createdAt');
  res.json({ payments: rows });
}));

module.exports = router;