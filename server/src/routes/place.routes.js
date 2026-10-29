const router = require('express').Router();
const SafePlace = require('../models/SafePlace');
const { auth, loadUser, requireFamily } = require('../middleware/auth');
const { asyncH } = require('../utils/asyncHandler');

router.use(auth, loadUser);

router.post('/', requireFamily('familyId'), asyncH(async (req, res) => {
  const { name, latitude, longitude, radius, notifyOnArrival, notifyOnDeparture, notifyUserIds } = req.body || {};
  if (!name || typeof latitude !== 'number' || typeof longitude !== 'number') {
    return res.status(400).json({ error: 'name, latitude, longitude required' });
  }
  const place = await SafePlace.create({
    ownerId: req.user._id, familyId: req.family._id, name, latitude, longitude,
    radius: Math.min(Math.max(radius || 150, 30), 1000),
    notifyOnArrival: notifyOnArrival !== false, notifyOnDeparture: notifyOnDeparture !== false,
    notifyUserIds: notifyUserIds || [req.user._id],
  });
  res.status(201).json({ place });
}));

router.get('/', requireFamily('familyId'), asyncH(async (req, res) => {
  const places = await SafePlace.find({
    familyId: req.family._id,
    $or: [{ ownerId: req.user._id }, { sharedWithFamily: true }],
  });
  res.json({ places });
}));

router.patch('/:placeId', asyncH(async (req, res) => {
  const place = await SafePlace.findOne({ _id: req.params.placeId, ownerId: req.user._id });
  if (!place) return res.status(404).json({ error: 'Place not found' });
  ['name', 'latitude', 'longitude', 'radius', 'notifyOnArrival', 'notifyOnDeparture', 'sharedWithFamily']
    .forEach((k) => { if (req.body?.[k] !== undefined) place[k] = req.body[k]; });
  await place.save();
  res.json({ place });
}));

router.delete('/:placeId', asyncH(async (req, res) => {
  const place = await SafePlace.findOne({ _id: req.params.placeId, ownerId: req.user._id });
  if (!place) return res.status(404).json({ error: 'Place not found' });
  await place.deleteOne();
  res.json({ ok: true });
}));

module.exports = router;
