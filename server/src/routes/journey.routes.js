const router = require('express').Router();
const Journey = require('../models/Journey');
const { auth, loadUser, requireFamily } = require('../middleware/auth');
const { asyncH } = require('../utils/asyncHandler');
const { io } = require('../sockets');
const { createNotifications } = require('../services/notification.service');

router.use(auth, loadUser);

router.post('/', requireFamily('familyId'), asyncH(async (req, res) => {
  const { destinationName, destination, expectedArrival, selectedContactIds = [] } = req.body || {};
  if (!destinationName || !destination?.latitude || !expectedArrival) {
    return res.status(400).json({ error: 'destinationName, destination, and expectedArrival required' });
  }
  const active = await Journey.findOne({ userId: req.user._id, status: 'active' });
  if (active) return res.status(409).json({ error: 'You already have an active journey' });
  const journey = await Journey.create({
    userId: req.user._id, familyId: req.family._id,
    destinationName, destination, expectedArrival,
    selectedContactIds,
  });
  io().to(`family:${req.family._id}`).emit('journey:started', {
    journeyId: String(journey._id), userId: String(req.user._id), destinationName,
  });
  await createNotifications(req.family.memberIds.filter((m) => !m.equals(req.user._id)),
    'journey_started', 'Journey started', `${req.user.name} started a journey to ${destinationName}.`, journey._id);
  res.status(201).json({ journey });
}));

router.get('/:journeyId', asyncH(async (req, res) => {
  const journey = await Journey.findById(req.params.journeyId);
  if (!journey) return res.status(404).json({ error: 'Journey not found' });
  const allowed = journey.userId.equals(req.user._id) ||
    journey.familyId.equals(req.user.familyId) && journey.selectedContactIds.some((c) => c.equals(req.user._id));
  if (!allowed) return res.status(403).json({ error: 'Not authorized for this journey' });
  res.json({ journey });
}));

router.patch('/:journeyId', asyncH(async (req, res) => {
  const journey = await Journey.findById(req.params.journeyId);
  if (!journey || !journey.userId.equals(req.user._id)) {
    return res.status(403).json({ error: 'Only the traveller can update the journey' });
  }
  if (req.body?.expectedArrival) journey.expectedArrival = new Date(req.body.expectedArrival);
  if (typeof req.body?.graceMinutes === 'number') journey.graceMinutes = req.body.graceMinutes;
  await journey.save();
  io().to(`family:${journey.familyId}`).emit('journey:updated', { journeyId: String(journey._id), expectedArrival: journey.expectedArrival });
  res.json({ journey });
}));

router.post('/:journeyId/check-in', asyncH(async (req, res) => {
  const journey = await Journey.findById(req.params.journeyId);
  if (!journey || !journey.userId.equals(req.user._id)) return res.status(403).json({ error: 'Not your journey' });
  journey.lastCheckInAt = new Date();
  if (journey.status === 'missed_checkin') journey.status = 'active';
  await journey.save();
  res.json({ journey });
}));

router.post('/:journeyId/complete', asyncH(async (req, res) => {
  const journey = await Journey.findById(req.params.journeyId);
  if (!journey || !journey.userId.equals(req.user._id)) return res.status(403).json({ error: 'Not your journey' });
  journey.status = 'completed';
  journey.completedAt = new Date();
  await journey.save();
  io().to(`family:${journey.familyId}`).emit('journey:completed', { journeyId: String(journey._id) });
  res.json({ journey });
}));

module.exports = router;
