const router = require('express').Router();
const Family = require('../models/Family');
const User = require('../models/User');
const { auth, loadUser, requireFamily, MAX_MEMBERS } = require('../middleware/auth');
const { asyncH } = require('../utils/asyncHandler');

router.use(auth, loadUser);

// Create family — creator becomes Family Manager
router.post('/', asyncH(async (req, res) => {
  const { name } = req.body || {};
  if (!name || !name.trim()) return res.status(400).json({ error: 'Family name required' });
  const family = new Family({ name: name.trim(), managerId: req.user._id, memberIds: [req.user._id] });
  const code = family.generateInvitation();
  await family.save();
  res.status(201).json({ family, invitationCode: code }); // code shown ONCE
}));

// Generate a new invite code (manager only)
router.post('/:familyId/invite', requireFamily('familyId', true), asyncH(async (req, res) => {
  const code = req.family.generateInvitation();
  await req.family.save();
  res.json({ invitationCode: code, expiresAt: req.family.invitationExpiresAt });
}));

// Join family with code
router.post('/join', asyncH(async (req, res) => {
  const { code } = req.body || {};
  if (!code) return res.status(400).json({ error: 'Invitation code required' });
  const families = await Family.find({ invitationCodeHash: { $ne: null }, memberIds: { $size: { $ne: -1 } } })
    .where('invitationExpiresAt').gt(new Date()).limit(200);
  let target = null;
  for (const f of families) { if (f.checkInvitation(code)) { target = f; break; } }
  if (!target) return res.status(404).json({ error: 'Invalid or expired invitation code' });
  if (target.memberIds.some((id) => id.equals(req.user._id))) {
    return res.status(409).json({ error: 'You are already a member' });
  }
  if (target.memberIds.length >= MAX_MEMBERS) {
    return res.status(409).json({ error: `Family is full (max ${MAX_MEMBERS} members)` });
  }
  target.memberIds.push(req.user._id);
  await target.save();
  res.json({ family: target });
}));

router.get('/:familyId', requireFamily(), asyncH(async (req, res) => {
  res.json({ family: req.family });
}));

router.get('/:familyId/members', requireFamily(), asyncH(async (req, res) => {
  const members = await User.find({ _id: { $in: req.family.memberIds } })
    .select('name email phoneNumber profileImage accountStatus');
  res.json({
    members: members.map((m) => ({
      ...m.toObject(),
      isManager: String(m._id) === String(req.family.managerId),
    })),
    managerId: req.family.managerId,
  });
}));

// Remove member (manager only, with password confirmation)
router.delete('/:familyId/members/:userId', requireFamily('familyId', true), asyncH(async (req, res) => {
  if (String(req.params.userId) === String(req.family.managerId)) {
    return res.status(400).json({ error: 'Transfer the manager role before removing the manager' });
  }
  req.family.memberIds = req.family.memberIds.filter((id) => !id.equals(req.params.userId));
  await req.family.save();
  res.json({ ok: true });
}));

// Transfer manager role (manager only, password confirmation)
router.patch('/:familyId/manager', requireFamily('familyId', true), asyncH(async (req, res) => {
  const newManagerId = req.body?.newManagerId;
  if (!req.family.memberIds.some((id) => String(id) === String(newManagerId))) {
    return res.status(400).json({ error: 'New manager must be a family member' });
  }
  req.family.managerId = newManagerId;
  await req.family.save();
  res.json({ family: req.family });
}));

// Leave family
router.post('/:familyId/leave', requireFamily(), asyncH(async (req, res) => {
  if (String(req.family.managerId) === String(req.user._id) && req.family.memberIds.length > 1) {
    return res.status(400).json({ error: 'Transfer the manager role before leaving' });
  }
  req.family.memberIds = req.family.memberIds.filter((id) => !id.equals(req.user._id));
  await req.family.save();
  res.json({ ok: true });
}));

module.exports = router;
