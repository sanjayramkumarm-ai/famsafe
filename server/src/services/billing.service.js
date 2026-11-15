const crypto = require('crypto');
const Razorpay = require('razorpay');
const Family = require('../models/Family');
const Payment = require('../models/Payment');
const Subscription = require('../models/Subscription');
const env = require('../config/env');
const { PLANS, DURATION_DAYS, activePlanKey, isPaid, memberLimit } = require('../config/plans');

const DAY = 86400000;
const httpErr = (status, message) => Object.assign(new Error(message), { status });

let client = null;
function rzp() {
  if (!env.RAZORPAY_KEY_ID || !env.RAZORPAY_KEY_SECRET) throw httpErr(503, 'Payments are not configured yet');
  if (!client) client = new Razorpay({ key_id: env.RAZORPAY_KEY_ID, key_secret: env.RAZORPAY_KEY_SECRET });
  return client;
}

function safeEq(a, b) {
  const x = Buffer.from(String(a)); const y = Buffer.from(String(b));
  return x.length === y.length && crypto.timingSafeEqual(x, y);
}
function checkCheckoutSignature(orderId, paymentId, signature) {
  if (!env.RAZORPAY_KEY_SECRET) return false;
  const exp = crypto.createHmac('sha256', env.RAZORPAY_KEY_SECRET).update(`${orderId}|${paymentId}`).digest('hex');
  return safeEq(exp, signature);
}
function checkWebhookSignature(rawBody, signature) {
  if (!env.RAZORPAY_WEBHOOK_SECRET || !rawBody || !signature) return false;
  const exp = crypto.createHmac('sha256', env.RAZORPAY_WEBHOOK_SECRET).update(rawBody).digest('hex');
  return safeEq(exp, signature);
}

// Only the owner of the caller's own family may buy. A client-sent family id is never used.
async function familyForPurchase(user) {
  const family = await Family.findOne({ memberIds: user._id });
  if (!family) throw httpErr(404, 'Create a family first');
  if (String(family.managerId) !== String(user._id)) throw httpErr(403, 'Only the family owner can buy or renew a membership');
  return family;
}

async function createOrder(user, planKey, mode) {
  const plan = PLANS[planKey];
  if (!plan || plan.key === 'free') throw httpErr(400, 'Choose a valid paid plan');
  const family = await familyForPurchase(user);
  if (family.membershipSuspended) throw httpErr(409, 'This membership is suspended. Please contact FamSafe support.');
  const cur = activePlanKey(family);
  if (PLANS[cur].rank > plan.rank) throw httpErr(409, 'Your family already has a higher active plan');
  if (mode === 'upgrade' && PLANS[cur].rank >= plan.rank) throw httpErr(409, 'Choose a higher plan to upgrade');
  if (mode === 'renew' && plan.key !== family.plan) throw httpErr(409, 'Renew your current plan, or use upgrade for a different one');
  const kind = cur === plan.key ? 'renew' : (cur === 'free' ? 'new' : 'upgrade');

  const receipt = `fs_${String(family._id).slice(-8)}_${Date.now().toString(36)}`;
  const order = await rzp().orders.create({
    amount: plan.amountPaise,                    // price comes from the server, never from the app
    currency: 'INR',
    receipt,
    notes: { familyId: String(family._id), ownerId: String(user._id), plan: plan.key, kind },
  });
  await Payment.create({
    familyId: family._id, ownerId: user._id, razorpayOrderId: order.id,
    amount: plan.amountPaise / 100, amountPaise: plan.amountPaise, currency: 'INR',
    status: 'created', plan: plan.key, kind,
  });
  return {
    orderId: order.id, amount: plan.amountPaise, currency: 'INR', keyId: env.RAZORPAY_KEY_ID,
    plan: plan.key, planName: plan.name, kind,
    prefill: { name: user.name, email: user.email, contact: user.phoneNumber || '' },
  };
}

// Asks Razorpay itself for the payment. Never trust the app's "success" callback.
async function confirmPaid(payment, razorpayPaymentId) {
  const rp = await rzp().payments.fetch(razorpayPaymentId);
  if (rp.order_id !== payment.razorpayOrderId) throw httpErr(400, 'Payment does not belong to this order');
  if (Number(rp.amount) !== payment.amountPaise || rp.currency !== payment.currency) throw httpErr(400, 'Payment amount mismatch');
  let st = rp.status;
  if (st === 'authorized') st = (await rzp().payments.capture(razorpayPaymentId, payment.amountPaise, payment.currency)).status;
  return st; // 'captured' means the money is in
}

// Safe to call twice, or from verify and webhook at the same time.
async function activate(payment) {
  const plan = PLANS[payment.plan];
  const family = await Family.findById(payment.familyId).select('plan planExpiresAt');
  if (!family) throw httpErr(404, 'Family not found');
  const now = new Date();
  const stillActive = activePlanKey(family, now) !== 'free';
  const base = payment.kind === 'renew' && stillActive ? new Date(family.planExpiresAt) : now;
  const expiry = new Date(base.getTime() + DURATION_DAYS * DAY);
  try {
    await Subscription.updateOne(
      { paymentId: payment.razorpayPaymentId },
      { $setOnInsert: {
          familyId: payment.familyId, ownerId: payment.ownerId, plan: payment.plan,
          amount: payment.amount, maxMembers: plan.maxMembers, status: 'active',
          startDate: now, expiryDate: expiry, paymentId: payment.razorpayPaymentId,
      } },
      { upsert: true }
    );
  } catch (e) { if (!e || e.code !== 11000) throw e; }
  const sub = await Subscription.findOne({ paymentId: payment.razorpayPaymentId });
  await Family.updateOne(
    { _id: payment.familyId, $or: [{ planExpiresAt: null }, { planExpiresAt: { $lt: sub.expiryDate } }] },
    { $set: { plan: sub.plan, planExpiresAt: sub.expiryDate, planStartedAt: sub.startDate, planAmount: sub.amount } }
  );
  await Subscription.updateMany({ familyId: payment.familyId, status: 'active', _id: { $ne: sub._id } }, { $set: { status: 'superseded' } });
  await Payment.updateOne({ _id: payment._id }, { $set: { activatedAt: new Date() } });
}

// Exactly one caller wins the created/failed -> paid switch. Anyone else is a duplicate.
async function settle(orderId, razorpayPaymentId, source) {
  const claimed = await Payment.findOneAndUpdate(
    { razorpayOrderId: orderId, status: { $in: ['created', 'failed'] } },
    { $set: { status: 'paid', razorpayPaymentId, paidAt: new Date(), settledBy: source }, $unset: { failureReason: '' } },
    { new: true }
  );
  let payment = claimed;
  if (!payment) {
    payment = await Payment.findOne({ razorpayOrderId: orderId });
    if (!payment) throw httpErr(404, 'Order not found');
    if (payment.status !== 'paid') throw httpErr(409, 'Order cannot be settled');
    if (payment.activatedAt) return { payment, duplicate: true };
  }
  await activate(payment);
  return { payment, duplicate: !claimed };
}

async function markFailed(orderId, reason, ownerId) {
  const q = { razorpayOrderId: orderId, status: 'created' };
  if (ownerId) q.ownerId = ownerId;
  await Payment.updateOne(q, { $set: { status: 'failed', failureReason: String(reason || 'failed').slice(0, 200) } });
}

function view(family, userId) {
  const now = new Date();
  const key = activePlanKey(family, now);
  const plan = PLANS[key];
  const paidEver = isPaid(family.plan);
  const expired = paidEver && key === 'free';
  const exp = family.planExpiresAt ? new Date(family.planExpiresAt) : null;
  const isOwner = String(family.managerId) === String(userId);
  return {
    familyId: family._id,
    plan: key,
    planName: plan.name,
    status: family.membershipSuspended ? 'suspended' : (!paidEver ? 'free' : (expired ? 'expired' : 'active')),
    purchasedPlan: paidEver ? family.plan : null,
    amount: key === 'free' ? 0 : (family.planAmount || plan.amountPaise / 100),
    startDate: family.planStartedAt || null,
    expiryDate: paidEver ? exp : null,
    daysLeft: !expired && exp ? Math.max(0, Math.ceil((exp - now) / DAY)) : null,
    memberCount: family.memberIds.length,
    maxMembers: memberLimit(family, now),
    overLimit: family.memberIds.length > memberLimit(family, now),
    isOwner,
    canPurchase: isOwner,
  };
}

const publicPlans = () => Object.values(PLANS).map((p) => ({
  key: p.key, name: p.name, price: p.amountPaise / 100, baseMembers: p.baseMembers,
  extraMembers: p.extraMembers, maxMembers: p.maxMembers, durationDays: p.key === 'free' ? null : DURATION_DAYS,
}));

module.exports = {
  httpErr, familyForPurchase, createOrder, confirmPaid, settle, markFailed,
  checkCheckoutSignature, checkWebhookSignature, view, publicPlans,
};