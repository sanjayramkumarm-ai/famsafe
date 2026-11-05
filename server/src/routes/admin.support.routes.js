const router = require('express').Router();
const mongoose = require('mongoose');
const SupportTicket = require('../models/SupportTicket');
const { requireAdmin, requirePerm } = require('../middleware/adminAuth');
const { audit } = require('../services/adminAudit');
const { asyncH } = require('../utils/asyncHandler');

router.use(requireAdmin);

const STATUSES = ['open', 'in_progress', 'resolved', 'closed'];

router.get('/support', requirePerm('support.view'), asyncH(async (req, res) => {
  const page = Math.max(1, parseInt(req.query.page, 10) || 1);
  const limit = 20;
  const f = STATUSES.includes(req.query.status) ? { status: req.query.status } : {};
  const [total, byStatus, rows] = await Promise.all([
    SupportTicket.countDocuments(f),
    SupportTicket.aggregate([{ $group: { _id: '$status', n: { $sum: 1 } } }]),
    SupportTicket.find(f).select('category subject status createdAt repliedAt').sort({ createdAt: -1 }).skip((page - 1) * limit).limit(limit).populate('userId', 'name email').lean(),
  ]);
  res.json({
    counts: Object.fromEntries(byStatus.map((s) => [s._id, s.n])),
    tickets: rows.map((t) => ({ id: t._id, category: t.category, subject: t.subject, status: t.status, user: t.userId ? t.userId.name : 'Deleted user', userEmail: t.userId ? t.userId.email : '', createdAt: t.createdAt, replied: !!t.repliedAt })),
    total, page, pages: Math.max(1, Math.ceil(total / limit)),
  });
}));

router.get('/support/:id', requirePerm('support.view'), asyncH(async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) return res.status(400).json({ error: 'Invalid ticket id' });
  const t = await SupportTicket.findById(req.params.id).populate('userId', 'name email').lean();
  if (!t) return res.status(404).json({ error: 'Ticket not found' });
  res.json({ ticket: { id: t._id, category: t.category, subject: t.subject, message: t.message, status: t.status, user: t.userId ? t.userId.name : 'Deleted user', userEmail: t.userId ? t.userId.email : '', createdAt: t.createdAt, reply: t.adminReply, repliedAt: t.repliedAt, repliedBy: t.repliedByEmail } });
}));

router.patch('/support/:id', requirePerm('support.manage'), asyncH(async (req, res) => {
  if (!mongoose.isValidObjectId(req.params.id)) return res.status(400).json({ error: 'Invalid ticket id' });
  const b = req.body || {};
  if (!STATUSES.includes(b.status)) return res.status(400).json({ error: 'Choose a valid status' });
  const reply = String(b.reply || '').trim().slice(0, 1000);
  const t = await SupportTicket.findById(req.params.id);
  if (!t) return res.status(404).json({ error: 'Ticket not found' });
  const from = t.status;
  const replyChanged = reply !== t.adminReply;
  t.status = b.status;
  if (replyChanged) { t.adminReply = reply; t.repliedAt = reply ? new Date() : null; t.repliedByEmail = reply ? req.admin.email : ''; }
  await t.save();
  await audit(req, 'support.ticket.update', { targetType: 'support_ticket', targetId: t._id, meta: { from, to: b.status, replyChanged } });
  res.json({ ok: true });
}));

module.exports = router;