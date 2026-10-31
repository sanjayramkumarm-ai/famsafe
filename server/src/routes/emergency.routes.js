const router = require('express').Router();
const EmergencyAlert = require('../models/EmergencyAlert');
const LocationUpdate = require('../models/LocationUpdate');
const { auth, loadUser, requireFamily } = require('../middleware/auth');
const { asyncH } = require('../utils/asyncHandler');
const io = require('../sockets'); // module exports the io() function itself
const { createNotifications } = require('../services/notification.service');

router.use(auth, loadUser);

router.post('/', requireFamily('familyId'), asyncH(async (req, res) => {
  const latest = await LocationUpdate.findOne({ userId: req.user._id }).sort({ recordedAt: -1 });
  const alert = await EmergencyAlert.create({
    userId: req.user._id, familyId: req.family._id,
    latitude: req.body?.latitude ?? latest?.latitude ?? null,
    longitude: req.body?.longitude ?? latest?.longitude ?? null,
    accuracy: req.body?.accuracy ?? latest?.accuracy ?? null,
    deliveryReceipts: req.family.memberIds
      .filter((m) => !m.equals(req.user._id))
      .map((m) => ({ recipientId: m, deliveredAt: null, acknowledgedAt: null })),
  });
  io().to(`family:${req.family._id}`).emit('emergency:created', {
    alertId: String(alert._id), userId: String(req.user._id), name: req.user.name, hasLocation: alert.latitude != null,
  });
  const n = await createNotifications(
    req.family.memberIds.filter((m) => !m.equals(req.user._id)),
    'sos', 'Emergency alert', `${req.user.name} triggered an SOS. Open FamSafe to see details.`, alert._id
  );
  // deliveryReceipts marked only when push provider confirms; here notifications are in-app
  res.status(201).json({ alert, notifiedCount: n.length, note: 'In-app delivery only. Configure FCM to enable push delivery.' });
}));

router.get('/:alertId', requireFamily('familyId'), asyncH(async (req, res) => {
  const alert = await EmergencyAlert.findOne({ _id: req.params.alertId, familyId: req.family._id });
  if (!alert) return res.status(404).json({ error: 'Alert not found' });
  res.json({ alert });
}));

router.post('/:alertId/acknowledge', requireFamily('familyId'), asyncH(async (req, res) => {
  const alert = await EmergencyAlert.findOne({ _id: req.params.alertId, familyId: req.family._id });
  if (!alert) return res.status(404).json({ error: 'Alert not found' });
  if (alert.status !== 'active') return res.status(409).json({ error: `Alert already ${alert.status}` });
  alert.status = 'acknowledged';
  alert.acknowledgedBy = req.user._id;
  alert.acknowledgedAt = new Date();
  alert.deliveryReceipts.forEach((r) => { if (r.recipientId.equals(req.user._id)) r.acknowledgedAt = new Date(); });
  await alert.save();
  io().to(`family:${req.family._id}`).emit('emergency:acknowledged', {
    alertId: String(alert._id), acknowledgedBy: req.user.name,
  });
  res.json({ alert });
}));

router.post('/:alertId/resolve', requireFamily('familyId'), asyncH(async (req, res) => {
  const alert = await EmergencyAlert.findOne({ _id: req.params.alertId, familyId: req.family._id });
  if (!alert) return res.status(404).json({ error: 'Alert not found' });
  alert.status = 'resolved';
  alert.resolvedAt = new Date();
  await alert.save();
  io().to(`family:${req.family._id}`).emit('emergency:acknowledged', { alertId: String(alert._id), resolved: true });
  res.json({ alert });
}));

module.exports = router;
