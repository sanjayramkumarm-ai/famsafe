const router = require('express').Router();
const rateLimit = require('express-rate-limit');
const mw = require('../middleware/auth');
const auth = typeof mw === 'function' ? mw : mw.auth;
const loadUser = mw.loadUser;
const SupportTicket = require('../models/SupportTicket');
const { asyncH } = require('../utils/asyncHandler');

if (typeof auth !== 'function' || typeof loadUser !== 'function') throw new Error('middleware/auth must export auth and loadUser');

const limiter = rateLimit({ windowMs: 60 * 60 * 1000, max: process.env.NODE_ENV === 'test' ? 1000 : 10, standardHeaders: true, legacyHeaders: false, message: { error: 'Too many messages. Try again later.' } });
const CATS = ['bug', 'feedback', 'question', 'other'];

router.post('/', auth, loadUser, limiter, asyncH(async (req, res) => {
  const b = req.body || {};
  const subject = String(b.subject || '').trim().slice(0, 100);
  const message = String(b.message || '').trim().slice(0, 2000);
  const category = CATS.includes(b.category) ? b.category : 'other';
  if (subject.length < 3) return res.status(400).json({ error: 'Subject is required (3+ characters)' });
  if (message.length < 10) return res.status(400).json({ error: 'Please write at least 10 characters' });
  const open = await SupportTicket.countDocuments({ userId: req.user._id, status: { $in: ['open', 'in_progress'] } });
  if (open >= 5) return res.status(429).json({ error: 'You already have 5 open requests. Please wait for a reply.' });
  const t = await SupportTicket.create({ userId: req.user._id, subject, message, category });
  res.status(201).json({ ticket: { id: t._id, status: t.status } });
}));

router.get('/mine', auth, loadUser, asyncH(async (req, res) => {
  const rows = await SupportTicket.find({ userId: req.user._id }).sort({ createdAt: -1 }).limit(30)
    .select('category subject message status adminReply repliedAt createdAt').lean();
  res.json({ tickets: rows.map((t) => ({ id: t._id, category: t.category, subject: t.subject, message: t.message, status: t.status, reply: t.adminReply, repliedAt: t.repliedAt, createdAt: t.createdAt })) });
}));

module.exports = router;