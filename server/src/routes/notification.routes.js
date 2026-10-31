const router = require('express').Router();
const Notification = require('../models/Notification');
const CheckIn = require('../models/CheckIn');
const { auth, loadUser, requireFamily } = require('../middleware/auth');
const { asyncH } = require('../utils/asyncHandler');
const io = require('../sockets'); // module exports the io() function itself

router.use(auth, loadUser);

router.get('/', asyncH(async (req, res) => {
  const notifications = await Notification.find({ recipientId: req.user._id })
    .sort({ createdAt: -1 }).limit(50);
  res.json({ notifications });
}));

router.post('/:id/read', asyncH(async (req, res) => {
  await Notification.findOneAndUpdate({ _id: req.params.id, recipientId: req.user._id }, { readAt: new Date() });
  res.json({ ok: true });
}));

// Check-in status
router.post('/:familyId/check-in', requireFamily('familyId'), asyncH(async (req, res) => {
  const { status, message } = req.body || {};
  if (!['safe', 'reached', 'travelling', 'need_help'].includes(status)) {
    return res.status(400).json({ error: 'Invalid status' });
  }
  const checkIn = await CheckIn.create({ userId: req.user._id, familyId: req.family._id, status, message: message || '' });
  io().to(`family:${req.family._id}`).emit('member:checkin', {
    userId: String(req.user._id), name: req.user.name, status, message: checkIn.message,
  });
  res.status(201).json({ checkIn });
}));

router.get('/:familyId/check-ins', requireFamily('familyId'), asyncH(async (req, res) => {
  const checkIns = await CheckIn.find({ familyId: req.family._id }).sort({ createdAt: -1 }).limit(50);
  res.json({ checkIns });
}));

module.exports = router;
