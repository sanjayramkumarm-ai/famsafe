const router = require('express').Router();
const Family = require('../models/Family');
const { auth, loadUser } = require('../middleware/auth');
const { asyncH } = require('../utils/asyncHandler');
const billing = require('../services/billing.service');

router.use(auth, loadUser);

// Any member can see the plan. Only the owner can buy.
router.get('/subscription', asyncH(async (req, res) => {
  const family = await Family.findOne({ memberIds: req.user._id });
  if (!family) return res.status(404).json({ error: 'You are not in a family' });
  res.json({ subscription: billing.view(family, req.user._id), plans: billing.publicPlans() });
}));

// Upgrade and renew only create a Razorpay order. Nothing is activated until payment is verified.
router.post('/upgrade', asyncH(async (req, res) => {
  res.status(201).json(await billing.createOrder(req.user, String((req.body && req.body.plan) || ''), 'upgrade'));
}));

router.post('/renew', asyncH(async (req, res) => {
  const family = await billing.familyForPurchase(req.user);
  const plan = String((req.body && req.body.plan) || family.plan || '');
  res.status(201).json(await billing.createOrder(req.user, plan, 'renew'));
}));

module.exports = router;