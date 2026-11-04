const router = require('express').Router();
const Notification = require('../models/Notification');
const CheckIn = require('../models/CheckIn');
const { auth, loadUser, requireFamily } = require('../middleware/auth');
const { asyncH } = require('../utils/asyncHandler');
const io = require('../sockets'); // module exports the io() function itself

router.use(auth, loadUser);

const LABEL = {
  safe: 'is safe',
  reached: 'has reached their destination',
  travelling: 'is travelling',
  need_help: 'needs help',
};

router.get('/', asyncH(async (req, res) => {
  const notifications = await Notification.find({ recipientId: req.user._id })
    .sort({ createdAt: -1 }).limit(50);
  res.json({ notifications });
}));

router.post('/:id/read', asyncH(async (req, res) => {
  await Notification.findOneAndUpdate({ _id: req.params.id, recipientId: req.user._id }, { readAt: new Date() });
  res.json({ ok: true });
}));

// Check-in status: saved, shown in every other member's Alerts tab, and pushed live.
router.post('/:familyId/check-in', requireFamily('familyId'), asyncH(async (req, res) => {
  const { status, message } = req.body || {};
  if (!Object.keys(LABEL).includes(status)) {
    return res.status(400).json({ error: 'Invalid status' });
  }
  const note = String(message || '').trim().slice(0, 200);
  const checkIn = await CheckIn.create({ userId: req.user._id, familyId: req.family._id, status, message: note });
  const others = req.family.memberIds.filter((id) => String(id) !== String(req.user._id));
  if (others.length) {
    await Notification.insertMany(others.map((id) => ({
      recipientId: id,
      type: 'checkin',
      title: status === 'need_help' ? `${req.user.name} needs help` : `${req.user.name} checked in`,
      message: `${req.user.name} ${LABEL[status]}.` + (note ? ` "${note}"` : ''),
      relatedEntityId: checkIn._id,
    })));
  }
  try {
    io().to(`family:${req.family._id}`).emit('member:checkin', {
      userId: String(req.user._id), name: req.user.name, status, message: note,
    });
  } catch (_) { /* sockets not ready */ }
  res.status(201).json({ checkIn, notified: others.length });
}));

router.get('/:familyId/check-ins', requireFamily('familyId'), asyncH(async (req, res) => {
  const checkIns = await CheckIn.find({ familyId: req.family._id }).sort({ createdAt: -1 }).limit(50);
  res.json({ checkIns });
}));

// Delete one of my own alerts (the user can only delete their own).
const isObjId = (v) => /^[a-f0-9]{24}$/i.test(String(v));
const deleteMine = asyncH(async (req, res) => {
  if (!isObjId(req.params.id)) return res.status(400).json({ error: 'Invalid notification id' });
  await Notification.deleteOne({ _id: req.params.id, recipientId: req.user._id });
  res.json({ ok: true });
});
router.post('/:id/delete', deleteMine);
router.delete('/:id', deleteMine);

module.exports = router;