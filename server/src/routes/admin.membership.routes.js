const router = require('express').Router();
const mongoose = require('mongoose');
const Family = require('../models/Family');
const User = require('../models/User');
const Payment = require('../models/Payment');
const Subscription = require('../models/Subscription');
const AuditLog = require('../models/AuditLog');
const { PLANS, DURATION_DAYS, MAX_CAP, activePlanKey, memberLimit, isPaid } = require('../config/plans');
const { requireAdmin, requirePerm } = require('../middleware/adminAuth');
const { audit } = require('../services/adminAudit');
const { asyncH } = require('../utils/asyncHandler');

router.use(requireAdmin);

const DAY = 864e5;
const esc = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const isId = (v) => /^[a-f0-9]{24}$/i.test(String(v || ''));
const paging = (q) => {
  const page = Math.max(1, parseInt(q.page, 10) || 1);
  const limit = Math.min(50, Math.max(1, parseInt(q.limit, 10) || 20));
  return { page, limit, skip: (page - 1) * limit };
};
const reasonOf = (b) => String((b && b.reason) || '').trim().slice(0, 300);
const effLimit = (f, now) => Math.min(MAX_CAP, Number(f.maxMembers) || MAX_CAP, memberLimit(f, now));
const statusOf = (f, now) => (f.membershipSuspended ? 'suspended'
  : isPaid(f.plan) ? (f.planExpiresAt && new Date(f.planExpiresAt) > now ? 'active' : 'expired') : 'free');

function famRow(f, owner, now) {
  return {
    id: f._id, name: f.name,
    ownerName: owner ? owner.name : 'Unknown', ownerEmail: owner ? owner.email : '',
    plan: activePlanKey(f, now), purchasedPlan: isPaid(f.plan) ? f.plan : null, status: statusOf(f, now),
    startedAt: f.planStartedAt || null, expiresAt: f.planExpiresAt || null,
    members: (f.memberIds || []).length, limit: effLimit(f, now),
    override: f.capacityOverride == null ? null : f.capacityOverride,
    suspended: !!f.membershipSuspended, createdAt: f.createdAt,
  };
}
async function getFamily(req, res) {
  if (!isId(req.params.id)) { res.status(400).json({ error: 'Invalid family id' }); return null; }
  const f = await Family.findById(req.params.id).select('-joinCodeHash -joinCodeEnc -invitationCodeHash').lean();
  if (!f) { res.status(404).json({ error: 'Family not found' }); return null; }
  return f;
}
const needReason = (res, reason) => {
  if (reason.length < 3) { res.status(400).json({ error: 'A reason is required (3+ characters)' }); return false; }
  return true;
};

// ---------- Dashboard numbers ----------
router.get('/membership/stats', requirePerm('membership.view'), asyncH(async (req, res) => {
  const now = new Date();
  const alive = { $gt: [{ $ifNull: ['$planExpiresAt', new Date(0)] }, now] };
  const bucket = { $switch: { branches: [
    { case: { $eq: [{ $ifNull: ['$membershipSuspended', false] }, true] }, then: 'suspended' },
    { case: { $and: [{ $eq: ['$plan', 'premium_plus'] }, alive] }, then: 'premium_plus' },
    { case: { $and: [{ $eq: ['$plan', 'premium'] }, alive] }, then: 'premium' },
    { case: { $in: ['$plan', ['premium', 'premium_plus']] }, then: 'expired' },
  ], default: 'free' } };
  const [fam, pay] = await Promise.all([
    Family.aggregate([{ $group: { _id: bucket, n: { $sum: 1 } } }]),
    Payment.aggregate([{ $match: { status: { $in: ['paid', 'failed'] } } }, { $group: { _id: '$status', n: { $sum: 1 }, amount: { $sum: '$amount' } } }]),
  ]);
  const f = Object.fromEntries(fam.map((x) => [x._id, x.n]));
  const p = Object.fromEntries(pay.map((x) => [x._id, x]));
  res.json({
    families: fam.reduce((a, x) => a + x.n, 0),
    free: f.free || 0, premium: f.premium || 0, premiumPlus: f.premium_plus || 0, expired: f.expired || 0, suspended: f.suspended || 0,
    successfulPayments: (p.paid && p.paid.n) || 0, failedPayments: (p.failed && p.failed.n) || 0,
    revenue: (p.paid && p.paid.amount) || 0,
    plans: Object.values(PLANS).map((x) => ({ key: x.key, name: x.name, price: x.amountPaise / 100, maxMembers: x.maxMembers })),
  });
}));

// ---------- Paid membership records (one row per payment) ----------
router.get('/membership/records', requirePerm('membership.view'), asyncH(async (req, res) => {
  const { page, limit, skip } = paging(req.query);
  const f = {};
  const st = String(req.query.status || 'paid');
  f.status = st === 'all' ? { $in: ['paid', 'failed'] } : (['paid', 'failed', 'created'].includes(st) ? st : 'paid');
  if (['premium', 'premium_plus'].includes(req.query.plan)) f.plan = req.query.plan;
  const q = String(req.query.q || '').trim().slice(0, 80);
  if (q) {
    const rx = new RegExp(esc(q), 'i');
    const [fams, users] = await Promise.all([
      Family.find({ name: rx }).select('_id').limit(200).lean(),
      User.find({ $or: [{ name: rx }, { email: rx }] }).select('_id').limit(200).lean(),
    ]);
    f.$or = [{ familyId: { $in: fams.map((x) => x._id) } }, { ownerId: { $in: users.map((x) => x._id) } }, { razorpayPaymentId: rx }, { razorpayOrderId: rx }];
    if (isId(q)) f.$or.push({ familyId: q });
  }
  const [total, rows] = await Promise.all([
    Payment.countDocuments(f),
    Payment.find(f).sort({ createdAt: -1 }).skip(skip).limit(limit).lean(),
  ]);
  const pids = rows.map((r) => r.razorpayPaymentId).filter(Boolean);
  const [fams, owners, subs] = await Promise.all([
    Family.find({ _id: { $in: rows.map((r) => r.familyId) } }).select('name memberIds plan planExpiresAt maxMembers capacityOverride membershipSuspended').lean(),
    User.find({ _id: { $in: rows.map((r) => r.ownerId) } }).select('name email').lean(),
    Subscription.find({ paymentId: { $in: pids } }).select('paymentId startDate expiryDate').lean(),
  ]);
  const F = new Map(fams.map((x) => [String(x._id), x]));
  const O = new Map(owners.map((x) => [String(x._id), x]));
  const S = new Map(subs.map((x) => [x.paymentId, x]));
  const now = new Date();
  res.json({
    records: rows.map((r) => {
      const fam = F.get(String(r.familyId)); const o = O.get(String(r.ownerId)); const sub = S.get(r.razorpayPaymentId);
      return {
        id: r._id, familyId: r.familyId, familyName: fam ? fam.name : 'Deleted family',
        ownerName: o ? o.name : 'Unknown', ownerEmail: o ? o.email : '',
        plan: r.plan, kind: r.kind, amount: r.status === 'paid' ? r.amount : 0,
        paymentId: r.razorpayPaymentId || '', status: r.status, paymentDate: r.paidAt || r.createdAt,
        startDate: sub ? sub.startDate : null, expiryDate: sub ? sub.expiryDate : null,
        members: fam ? fam.memberIds.length : null, maxMembers: fam ? effLimit(fam, now) : null,
      };
    }),
    total, page, pages: Math.max(1, Math.ceil(total / limit)),
  });
}));

// ---------- All families with membership state ----------
router.get('/membership/families', requirePerm('membership.view'), asyncH(async (req, res) => {
  const { page, limit, skip } = paging(req.query);
  const now = new Date();
  const PAID = ['premium', 'premium_plus'];
  const notSusp = { membershipSuspended: { $ne: true } };
  const VIEWS = {
    free: { plan: { $nin: PAID }, ...notSusp },
    premium: { plan: 'premium', planExpiresAt: { $gt: now }, ...notSusp },
    premium_plus: { plan: 'premium_plus', planExpiresAt: { $gt: now }, ...notSusp },
    expired: { plan: { $in: PAID }, planExpiresAt: { $lte: now }, ...notSusp },
    suspended: { membershipSuspended: true },
  };
  const f = Object.prototype.hasOwnProperty.call(VIEWS, req.query.view) ? { ...VIEWS[req.query.view] } : {};
  const q = String(req.query.q || '').trim().slice(0, 80);
  if (q) {
    const rx = new RegExp(esc(q), 'i');
    const users = await User.find({ $or: [{ name: rx }, { email: rx }] }).select('_id').limit(200).lean();
    f.$and = [{ $or: [{ name: rx }, { managerId: { $in: users.map((u) => u._id) } }, ...(isId(q) ? [{ _id: q }] : [])] }];
  }
  const [total, rows] = await Promise.all([
    Family.countDocuments(f),
    Family.find(f).select('name managerId memberIds plan planExpiresAt planStartedAt maxMembers capacityOverride membershipSuspended createdAt').sort({ createdAt: -1 }).skip(skip).limit(limit).lean(),
  ]);
  const owners = await User.find({ _id: { $in: rows.map((r) => r.managerId) } }).select('name email').lean();
  const O = new Map(owners.map((x) => [String(x._id), x]));
  res.json({ families: rows.map((r) => famRow(r, O.get(String(r.managerId)), now)), total, page, pages: Math.max(1, Math.ceil(total / limit)) });
}));

// ---------- One family: full detail + complete payment history ----------
router.get('/membership/families/:id', requirePerm('membership.view'), asyncH(async (req, res) => {
  const f = await getFamily(req, res); if (!f) return;
  const now = new Date();
  const [owner, subs, pays, logs] = await Promise.all([
    User.findById(f.managerId).select('name email').lean(),
    Subscription.find({ familyId: f._id }).sort({ createdAt: -1 }).limit(50).lean(),
    Payment.find({ familyId: f._id }).sort({ createdAt: -1 }).limit(100).lean(),
    AuditLog.find({ targetType: 'family', targetId: String(f._id), action: /^membership\./ }).sort({ _id: -1 }).limit(50).lean(),
  ]);
  res.json({
    family: { ...famRow(f, owner, now), planLimit: PLANS[activePlanKey(f, now)].maxMembers },
    subscriptions: subs.map((s) => ({ id: s._id, plan: s.plan, amount: s.amount, status: s.status, startDate: s.startDate, expiryDate: s.expiryDate, paymentId: s.paymentId, source: s.source || 'razorpay' })),
    payments: pays.map((p) => ({ id: p._id, orderId: p.razorpayOrderId, paymentId: p.razorpayPaymentId || '', plan: p.plan, kind: p.kind, amount: p.amount, status: p.status, reason: p.failureReason || '', at: p.paidAt || p.createdAt })),
    history: logs.map((l) => ({ id: l._id, at: l.at, admin: l.adminEmail, action: l.action, reason: l.reason, meta: l.meta })),
  });
}));

// ---------- Manual controls (Super Admin only; every one needs a reason and is audit-logged) ----------
const manage = requirePerm('membership.manage');

router.post('/membership/families/:id/plan', manage, asyncH(async (req, res) => {
  const f = await getFamily(req, res); if (!f) return;
  const plan = String((req.body && req.body.plan) || '');
  const reason = reasonOf(req.body);
  if (!['free', 'premium', 'premium_plus'].includes(plan)) return res.status(400).json({ error: 'Choose Free, Premium or Premium Plus' });
  if (!needReason(res, reason)) return;
  const now = new Date();
  const before = { plan: f.plan, status: statusOf(f, now), expiresAt: f.planExpiresAt || null };
  let expiry = null;
  if (plan === 'free') {
    await Family.updateOne({ _id: f._id }, { $set: { plan: 'free', planExpiresAt: null, planStartedAt: null, planAmount: 0 } });
    await Subscription.updateMany({ familyId: f._id, status: 'active' }, { $set: { status: 'superseded' } });
  } else {
    const raw = req.body.days;
    const d = raw === undefined || raw === null || raw === '' ? null : Number(raw);
    if (d !== null && (!Number.isInteger(d) || d < 1 || d > 365)) return res.status(400).json({ error: 'Days must be a whole number from 1 to 365' });
    const activeNow = isPaid(f.plan) && f.planExpiresAt && new Date(f.planExpiresAt) > now;
    expiry = d === null && activeNow ? new Date(f.planExpiresAt) : new Date(now.getTime() + (d || DURATION_DAYS) * DAY);
    await Subscription.updateMany({ familyId: f._id, status: 'active' }, { $set: { status: 'superseded' } });
    await Subscription.create({
      familyId: f._id, ownerId: f.managerId, plan, amount: 0, maxMembers: PLANS[plan].maxMembers, status: 'active',
      startDate: now, expiryDate: expiry, paymentId: `admin_${f._id}_${Date.now().toString(36)}`, source: 'admin', grantedBy: req.admin._id,
    });
    await Family.updateOne({ _id: f._id }, { $set: { plan, planExpiresAt: expiry, planStartedAt: now, planAmount: 0 } });
  }
  await audit(req, 'membership.plan.change', { targetType: 'family', targetId: f._id, reason, meta: { from: before, to: { plan, expiresAt: expiry }, complimentary: plan !== 'free' } });
  res.json({ ok: true });
}));

router.post('/membership/families/:id/extend', manage, asyncH(async (req, res) => {
  const f = await getFamily(req, res); if (!f) return;
  const d = Number(req.body && req.body.days);
  const reason = reasonOf(req.body);
  if (!Number.isInteger(d) || d < 1 || d > 365) return res.status(400).json({ error: 'Days must be a whole number from 1 to 365' });
  if (!isPaid(f.plan)) return res.status(400).json({ error: 'The Free plan has no expiry. Use Change plan to give a paid plan first.' });
  if (!needReason(res, reason)) return;
  const now = new Date();
  const base = f.planExpiresAt && new Date(f.planExpiresAt) > now ? new Date(f.planExpiresAt) : now;
  const expiry = new Date(base.getTime() + d * DAY);
  await Family.updateOne({ _id: f._id }, { $set: { planExpiresAt: expiry } });
  const last = await Subscription.findOne({ familyId: f._id }).sort({ expiryDate: -1 });
  if (last) {
    await Subscription.updateMany({ familyId: f._id, status: 'active', _id: { $ne: last._id } }, { $set: { status: 'superseded' } });
    await Subscription.updateOne({ _id: last._id }, { $set: { status: 'active', expiryDate: expiry } });
  } else {
    await Subscription.create({ familyId: f._id, ownerId: f.managerId, plan: f.plan, amount: 0, maxMembers: PLANS[f.plan].maxMembers, status: 'active', startDate: now, expiryDate: expiry, paymentId: `admin_${f._id}_${Date.now().toString(36)}`, source: 'admin', grantedBy: req.admin._id });
  }
  await audit(req, 'membership.extend', { targetType: 'family', targetId: f._id, reason, meta: { days: d, from: f.planExpiresAt || null, to: expiry } });
  res.json({ ok: true });
}));

router.post('/membership/families/:id/capacity', manage, asyncH(async (req, res) => {
  const f = await getFamily(req, res); if (!f) return;
  const reason = reasonOf(req.body);
  const raw = req.body && req.body.capacity;
  let cap = null;
  if (raw !== null && raw !== undefined && raw !== '') {
    cap = Number(raw);
    if (!Number.isInteger(cap) || cap < 1 || cap > MAX_CAP) return res.status(400).json({ error: `Capacity must be a whole number from 1 to ${MAX_CAP}, or empty to remove the override` });
  }
  if (!needReason(res, reason)) return;
  const set = { capacityOverride: cap };
  if (cap !== null && cap > (Number(f.maxMembers) || MAX_CAP)) set.maxMembers = cap; // owner's own cap must not block the increase
  await Family.updateOne({ _id: f._id }, { $set: set }); // existing members are never removed
  const members = (f.memberIds || []).length;
  await audit(req, 'membership.capacity.change', { targetType: 'family', targetId: f._id, reason, meta: { from: f.capacityOverride == null ? null : f.capacityOverride, to: cap, members } });
  res.json({ ok: true, members, overLimit: cap !== null && members > cap });
}));

router.post('/membership/families/:id/suspend', manage, asyncH(async (req, res) => {
  const f = await getFamily(req, res); if (!f) return;
  const reason = reasonOf(req.body);
  if (!needReason(res, reason)) return;
  if (f.membershipSuspended) return res.status(409).json({ error: 'Already suspended' });
  await Family.updateOne({ _id: f._id }, { $set: { membershipSuspended: true, suspendedAt: new Date() } });
  await audit(req, 'membership.suspend', { targetType: 'family', targetId: f._id, reason, meta: { plan: f.plan } });
  res.json({ ok: true });
}));

router.post('/membership/families/:id/restore', manage, asyncH(async (req, res) => {
  const f = await getFamily(req, res); if (!f) return;
  const reason = reasonOf(req.body);
  if (!needReason(res, reason)) return;
  if (!f.membershipSuspended) return res.status(409).json({ error: 'This membership is not suspended' });
  await Family.updateOne({ _id: f._id }, { $set: { membershipSuspended: false, suspendedAt: null } });
  await audit(req, 'membership.restore', { targetType: 'family', targetId: f._id, reason, meta: { plan: f.plan } });
  res.json({ ok: true });
}));

module.exports = router;