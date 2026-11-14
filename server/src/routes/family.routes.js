const router = require('express').Router();
const mongoose = require('mongoose');
const rateLimit = require('express-rate-limit');
const Family = require('../models/Family');
const User = require('../models/User');
const Invitation = require('../models/Invitation');
const LocationShare = require('../models/LocationShare');
const { auth, loadUser, MAX_MEMBERS } = require('../middleware/auth');
const { asyncH } = require('../utils/asyncHandler');
const familyCode = require('../utils/familyCode');
const { memberLimit, memberLimitExpr } = require('../config/plans');

const MAX = Number(MAX_MEMBERS) || 10;
const MIN_CAP = Math.min(4, MAX);
const ID_RE = /^[a-f0-9]{24}$/i;
const isId = (v) => ID_RE.test(String(v));
const oid = (v) => new mongoose.Types.ObjectId(String(v));
const same = (a, b) => String(a) === String(b);
const clamp = (n, lo, hi, d) => {
  const x = Number(n);
  return Number.isFinite(x) ? Math.min(hi, Math.max(lo, Math.floor(x))) : d;
};

// Brute-force guard for code guessing: 10 attempts / 15 min per user.
const joinLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: process.env.NODE_ENV === 'test' ? 1000 : 10,
  standardHeaders: true,
  legacyHeaders: false,
  keyGenerator: (req) => String(req.userId || 'anon'),
  message: { error: 'Too many attempts. Please try again in a few minutes.' },
});

router.use(auth, loadUser);

// ---------- helpers ----------
function roleOf(family, userId) {
  if (same(family.managerId, userId)) return 'owner';
  if ((family.adminIds || []).some((id) => same(id, userId))) return 'admin';
  if (family.memberIds.some((id) => same(id, userId))) return 'member';
  return null;
}

const capOf = (f) => Math.min(MAX, Number(f.maxMembers) || MAX, memberLimit(f));

const summary = (f) => ({
  id: f._id,
  _id: f._id,
  name: f.name,
  managerId: f.managerId,
  createdAt: f.createdAt,
  memberCount: f.memberIds.length,
  maxMembers: capOf(f),
  availableSpaces: Math.max(0, capOf(f) - f.memberIds.length),
  maxAllowed: Math.min(MAX, memberLimit(f)),
  plan: require('../config/plans').activePlanKey(f),
  planExpiresAt: f.planExpiresAt || null,
});

// Non-async on purpose: returns the middleware function itself.
function loadFamily(opts = {}) {
  return async (req, res, next) => {
    try {
      if (!isId(req.params.familyId)) return res.status(400).json({ error: 'Invalid family id' });
      const family = await Family.findById(req.params.familyId);
      if (!family) return res.status(404).json({ error: 'Family not found' });
      const role = roleOf(family, req.user._id);
      if (!role) return res.status(403).json({ error: 'Not a member of this family' });
      if (opts.roles && !opts.roles.includes(role)) {
        return res.status(403).json({ error: 'You do not have permission to do that' });
      }
      req.family = family;
      req.role = role;
      next();
    } catch (e) { next(e); }
  };
}

// Privacy: no email, phone or coordinates. Only what the family list needs.
async function listMembers(family, viewerId) {
  const users = await User.find({ _id: { $in: family.memberIds }, accountStatus: 'active' })
    .select('name profileImage');
  const rank = { owner: 0, admin: 1, member: 2 };
  return users
    .map((u) => {
      const info = (family.memberInfo || []).find((i) => same(i.userId, u._id));
      const role = roleOf(family, u._id);
      return {
        id: u._id,
        _id: u._id,
        name: u.name,
        profileImage: u.profileImage || '',
        role,
        isManager: role === 'owner',
        isMe: same(u._id, viewerId),
        joinedAt: info ? info.joinedAt : null,
        shareLocation: !!(info && info.shareLocation),
      };
    })
    .sort((a, b) => rank[a.role] - rank[b.role] || a.name.localeCompare(b.name));
}

function serializeInvitation(i) {
  const now = Date.now();
  let status = 'active';
  if (i.revokedAt) status = 'revoked';
  else if (i.expiresAt.getTime() <= now) status = 'expired';
  else if (i.usedCount >= i.maxUses) status = 'used_up';
  return {
    id: i._id,
    codeHint: i.codeHint,
    expiresAt: i.expiresAt,
    maxUses: i.maxUses,
    usedCount: i.usedCount,
    createdAt: i.createdAt,
    status,
  };
}

async function createInvitation(familyId, userId, { hours = 24, maxUses = 5 } = {}) {
  for (let attempt = 0; attempt < 5; attempt++) {
    const code = Invitation.generateCode();
    try {
      const inv = await Invitation.create({
        familyId,
        codeHash: Invitation.hashCode(code),
        codeHint: code.slice(-2),
        createdBy: userId,
        expiresAt: new Date(Date.now() + hours * 3600 * 1000),
        maxUses,
      });
      return { inv, code };
    } catch (e) {
      if (e && e.code === 11000) continue; // hash collision, try another code
      throw e;
    }
  }
  throw new Error('Could not generate a unique invitation code');
}

// ---------- permanent family code ----------
async function ensureFamilyCode(family, { force = false } = {}) {
  if (!force && family.joinCodeEnc) {
    const plain = familyCode.decrypt(family.joinCodeEnc);
    if (plain) return plain;
  }
  for (let attempt = 0; attempt < 5; attempt++) {
    const code = Invitation.generateCode();
    const filter = { _id: family._id };
    if (!force) filter.joinCodeEnc = family.joinCodeEnc || null; // only set if nobody else did first
    try {
      const r = await Family.updateOne(filter, {
        $set: { joinCodeHash: Invitation.hashCode(code), joinCodeEnc: familyCode.encrypt(code) },
      });
      if (r.modifiedCount === 1) return code;
      const fresh = await Family.findById(family._id).select('joinCodeEnc');
      const plain = fresh && fresh.joinCodeEnc ? familyCode.decrypt(fresh.joinCodeEnc) : null;
      if (plain) return plain;
    } catch (e) {
      if (e && e.code === 11000) continue;
      throw e;
    }
  }
  throw new Error('Could not generate a family code');
}

// ---------- create / mine / join ----------
router.post('/', asyncH(async (req, res) => {
  const name = String((req.body && req.body.name) || '').trim();
  if (name.length < 2 || name.length > 60) {
    return res.status(400).json({ error: 'Family name must be 2 to 60 characters' });
  }
  const existing = await Family.findOne({ memberIds: req.user._id }).select('_id');
  if (existing) {
    return res.status(409).json({ error: 'You are already in a family. Leave it before creating another.' });
  }
  const family = await Family.create({
    name,
    managerId: req.user._id,
    memberIds: [req.user._id],
    memberInfo: [{ userId: req.user._id, shareLocation: false }],
  });
  const { inv, code } = await createInvitation(family._id, req.user._id);
  res.status(201).json({
    family: summary(family),
    role: 'owner',
    invitationCode: code, // shown ONCE
    invitation: serializeInvitation(inv),
  });
}));

router.get('/mine', asyncH(async (req, res) => {
  const family = await Family.findOne({ memberIds: req.user._id });
  if (!family) return res.json({ family: null });
  const role = roleOf(family, req.user._id);
  if (req.query.lite === '1') {
    // The map only needs the family id and the caller's own consent flag.
    const info = (family.memberInfo || []).find((i) => same(i.userId, req.user._id));
    return res.json({
      family: summary(family),
      role,
      members: [{ id: req.user._id, _id: req.user._id, isMe: true, role, shareLocation: !!(info && info.shareLocation) }],
    });
  }
  const members = await listMembers(family, req.user._id);
  let invitations = [];
  if (role === 'owner') {
    const rows = await Invitation.find({
      familyId: family._id, revokedAt: null, expiresAt: { $gt: new Date() },
    }).sort({ createdAt: -1 }).limit(20);
    invitations = rows.filter((i) => i.usedCount < i.maxUses).map(serializeInvitation);
  }
  let code = null;
  try { code = await ensureFamilyCode(family); } catch (e) { console.error('family code:', e.message); }
  res.json({ family: summary(family), role, members, invitations, familyCode: code });
}));

router.post('/join', joinLimiter, asyncH(async (req, res) => {
  const code = Invitation.normalize(req.body && req.body.code);
  if (!code) return res.status(400).json({ error: 'Invitation code required' });
  const codeHash = Invitation.hashCode(code);

  // The code is either a one-off invitation or the family's permanent code.
  const inv = await Invitation.findOne({ codeHash });
  let familyId;
  if (inv) {
    if (inv.revokedAt) return res.status(410).json({ error: 'This invitation has been revoked' });
    if (inv.expiresAt.getTime() <= Date.now()) return res.status(410).json({ error: 'This invitation has expired' });
    if (inv.usedCount >= inv.maxUses) return res.status(410).json({ error: 'This invitation has reached its usage limit' });
    familyId = inv.familyId;
  } else {
    const byCode = await Family.findOne({ joinCodeHash: codeHash }).select('_id');
    if (!byCode) return res.status(404).json({ error: 'Invalid or expired invitation code' });
    familyId = byCode._id;
  }

  const current = await Family.findOne({ memberIds: req.user._id }).select('_id');
  if (current) {
    return res.status(409).json({
      error: same(current._id, familyId)
        ? 'You are already a member of this family'
        : 'Leave your current family before joining another',
    });
  }

  // Atomic add: not already a member AND still room under the owner's capacity (owner counts).
  const family = await Family.findOneAndUpdate(
    {
      _id: familyId,
      memberIds: { $ne: req.user._id },
      $expr: { $lt: [{ $size: '$memberIds' }, { $min: [{ $ifNull: ['$maxMembers', MAX] }, memberLimitExpr()] }] },
    },
    { $push: { memberIds: req.user._id, memberInfo: { userId: req.user._id, joinedAt: new Date(), shareLocation: false } } },
    { new: true }
  );
  if (!family) {
    const f = await Family.findById(familyId).select('memberIds maxMembers plan planExpiresAt');
    if (!f) return res.status(404).json({ error: 'Invalid or expired invitation code' });
    if (f.memberIds.some((id) => same(id, req.user._id))) {
      return res.status(409).json({ error: 'You are already a member of this family' });
    }
    return res.status(409).json({ error: `This family is full (${capOf(f)} members). Ask the owner to upgrade the membership.` });
  }

  // One-off invitations are consumed atomically. If it lost a race, undo the join.
  if (inv) {
    const used = await Invitation.findOneAndUpdate(
      { _id: inv._id, revokedAt: null, expiresAt: { $gt: new Date() }, $expr: { $lt: ['$usedCount', '$maxUses'] } },
      { $inc: { usedCount: 1 }, $addToSet: { usedBy: req.user._id } },
      { new: true }
    );
    if (!used) {
      await Family.updateOne(
        { _id: familyId },
        { $pull: { memberIds: req.user._id, adminIds: req.user._id, memberInfo: { userId: req.user._id } } }
      );
      return res.status(410).json({ error: 'This invitation is no longer valid' });
    }
  }

  res.json({ family: summary(family), role: 'member' });
}));
// ---------- single family ----------
router.get('/:familyId', loadFamily(), asyncH(async (req, res) => {
  res.json({ family: summary(req.family), role: req.role });
}));

router.get('/:familyId/members', loadFamily(), asyncH(async (req, res) => {
  res.json({ members: await listMembers(req.family, req.user._id), managerId: req.family.managerId });
}));

// ---------- family code and capacity ----------
// Any member can read the code. Only the owner can replace it.
router.get('/:familyId/code', loadFamily(), asyncH(async (req, res) => {
  res.json({ familyCode: await ensureFamilyCode(req.family) });
}));

router.post('/:familyId/code/regenerate', loadFamily({ roles: ['owner'] }), asyncH(async (req, res) => {
  res.json({ familyCode: await ensureFamilyCode(req.family, { force: true }) });
}));

// Owner only. Applies only while the family has <= n members, so nobody is ever removed.
const capacityHandler = asyncH(async (req, res) => {
  const n = Number(req.body && req.body.maxMembers);
  if (Number.isInteger(n) && n > memberLimit(req.family)) {
    return res.status(403).json({ error: 'Upgrade your membership to increase the family capacity.' });
  }
  if (!Number.isInteger(n) || n < MIN_CAP || n > MAX) {
    return res.status(400).json({ error: `Capacity must be a whole number from ${MIN_CAP} to ${MAX}` });
  }
  const fam = await Family.findOneAndUpdate(
    { _id: req.family._id, $expr: { $lte: [{ $size: '$memberIds' }, n] } },
    { $set: { maxMembers: n } },
    { new: true }
  );
  if (!fam) {
    const f = await Family.findById(req.family._id).select('memberIds');
    const count = f ? f.memberIds.length : 0;
    return res.status(409).json({ error: `Capacity cannot be lower than the current ${count} members. Remove a member first.` });
  }
  res.json({ family: summary(fam) });
});
router.post('/:familyId/capacity', loadFamily({ roles: ['owner'] }), capacityHandler);
router.patch('/:familyId/capacity', loadFamily({ roles: ['owner'] }), capacityHandler);

// ---------- invitations (owner only) ----------
const createInvitationHandler = asyncH(async (req, res) => {
  if (req.family.memberIds.length >= capOf(req.family)) {
    return res.status(409).json({ error: `Family is full (${capOf(req.family)} members). Upgrade the membership to invite more people.` });
  }
  const hours = clamp(req.body && req.body.expiresInHours, 1, 168, 24);
  const maxUses = clamp(req.body && req.body.maxUses, 1, 20, 5);
  const active = await Invitation.countDocuments({
    familyId: req.family._id, revokedAt: null, expiresAt: { $gt: new Date() },
  });
  if (active >= 10) {
    return res.status(409).json({ error: 'Too many active invitations. Revoke one first.' });
  }
  const { inv, code } = await createInvitation(req.family._id, req.user._id, { hours, maxUses });
  res.status(201).json({ invitationCode: code, expiresAt: inv.expiresAt, invitation: serializeInvitation(inv) });
});
router.post('/:familyId/invitations', loadFamily({ roles: ['owner'] }), createInvitationHandler);
router.post('/:familyId/invite', loadFamily({ roles: ['owner'] }), createInvitationHandler); // old path

router.get('/:familyId/invitations', loadFamily({ roles: ['owner'] }), asyncH(async (req, res) => {
  const rows = await Invitation.find({ familyId: req.family._id }).sort({ createdAt: -1 }).limit(30);
  res.json({ invitations: rows.map(serializeInvitation) });
}));

const revokeHandler = asyncH(async (req, res) => {
  if (!isId(req.params.invitationId)) return res.status(400).json({ error: 'Invalid invitation id' });
  const inv = await Invitation.findOneAndUpdate(
    { _id: req.params.invitationId, familyId: req.family._id, revokedAt: null },
    { revokedAt: new Date() },
    { new: true }
  );
  if (!inv) return res.status(404).json({ error: 'Invitation not found or already revoked' });
  res.json({ ok: true, invitation: serializeInvitation(inv) });
});
router.post('/:familyId/invitations/:invitationId/revoke', loadFamily({ roles: ['owner'] }), revokeHandler);
router.delete('/:familyId/invitations/:invitationId', loadFamily({ roles: ['owner'] }), revokeHandler);

// A member's profile photo, visible only to people in the same family.
router.get('/:familyId/members/:userId/photo', loadFamily(), asyncH(async (req, res) => {
  const { userId } = req.params;
  if (!isId(userId)) return res.status(400).json({ error: 'Invalid user id' });
  if (!req.family.memberIds.some((id) => same(id, userId))) return res.status(404).json({ error: 'Member not found' });
  const p = await require('../models/ProfilePhoto').findOne({ userId });
  if (!p) return res.status(404).json({ error: 'No profile photo' });
  res.set({ 'Content-Type': p.contentType, 'Cache-Control': 'private, no-cache', 'X-Content-Type-Options': 'nosniff' });
  res.send(Buffer.from(p.data));
}));

// ---------- member management ----------
const removeMember = asyncH(async (req, res) => {
  const { userId } = req.params;
  if (!isId(userId)) return res.status(400).json({ error: 'Invalid user id' });
  if (same(userId, req.user._id)) return res.status(400).json({ error: 'Use "Leave family" to remove yourself' });
  if (same(userId, req.family.managerId)) return res.status(400).json({ error: 'The owner cannot be removed' });
  if (!req.family.memberIds.some((id) => same(id, userId))) return res.status(404).json({ error: 'Member not found' });
  const targetIsAdmin = (req.family.adminIds || []).some((id) => same(id, userId));
  if (req.role === 'admin' && targetIsAdmin) return res.status(403).json({ error: 'Admins cannot remove other admins' });
  await Family.updateOne(
    { _id: req.family._id },
    { $pull: { memberIds: oid(userId), adminIds: oid(userId), memberInfo: { userId: oid(userId) } } }
  );
  res.json({ ok: true });
});
router.post('/:familyId/members/:userId/remove', loadFamily({ roles: ['owner', 'admin'] }), removeMember);
router.delete('/:familyId/members/:userId', loadFamily({ roles: ['owner', 'admin'] }), removeMember);

// Only the owner can change roles, and never their own: nobody can self-promote.
router.post('/:familyId/members/:userId/role', loadFamily({ roles: ['owner'] }), asyncH(async (req, res) => {
  const { userId } = req.params;
  const role = req.body && req.body.role;
  if (!isId(userId)) return res.status(400).json({ error: 'Invalid user id' });
  if (!['admin', 'member'].includes(role)) return res.status(400).json({ error: 'Role must be "admin" or "member"' });
  if (same(userId, req.user._id)) return res.status(403).json({ error: 'You cannot change your own role' });
  if (same(userId, req.family.managerId)) return res.status(400).json({ error: 'The owner role cannot be changed here' });
  if (!req.family.memberIds.some((id) => same(id, userId))) return res.status(404).json({ error: 'Member not found' });
  await Family.updateOne(
    { _id: req.family._id },
    role === 'admin' ? { $addToSet: { adminIds: oid(userId) } } : { $pull: { adminIds: oid(userId) } }
  );
  res.json({ ok: true, role });
}));

const transferHandler = asyncH(async (req, res) => {
  const newId = (req.body && (req.body.newManagerId || req.body.userId)) || '';
  if (!isId(newId)) return res.status(400).json({ error: 'Invalid user id' });
  if (same(newId, req.user._id)) return res.status(400).json({ error: 'You are already the owner' });
  if (!req.family.memberIds.some((id) => same(id, newId))) {
    return res.status(400).json({ error: 'New owner must be a family member' });
  }
  await Family.updateOne({ _id: req.family._id }, { $set: { managerId: oid(newId) }, $pull: { adminIds: oid(newId) } });
  await Family.updateOne({ _id: req.family._id }, { $addToSet: { adminIds: req.user._id } });
  const fresh = await Family.findById(req.family._id);
  res.json({ family: summary(fresh) });
});
router.patch('/:familyId/manager', loadFamily({ roles: ['owner'] }), transferHandler);
router.post('/:familyId/manager', loadFamily({ roles: ['owner'] }), transferHandler);

// Location-sharing consent: a member can only change their OWN flag.
router.post('/:familyId/consent', loadFamily(), asyncH(async (req, res) => {
  const val = req.body && req.body.shareLocation;
  if (typeof val !== 'boolean') return res.status(400).json({ error: 'shareLocation must be true or false' });
  const r = await Family.updateOne(
    { _id: req.family._id, 'memberInfo.userId': req.user._id },
    { $set: { 'memberInfo.$.shareLocation': val } }
  );
  if (r.matchedCount === 0) {
    await Family.updateOne(
      { _id: req.family._id },
      { $push: { memberInfo: { userId: req.user._id, joinedAt: new Date(), shareLocation: val } } }
    );
  }
  await LocationShare.findOneAndUpdate({ userId: req.user._id }, { $set: { familyId: req.family._id, sharingEnabled: val } }, { upsert: true, setDefaultsOnInsert: true });
  try { require('../sockets')().to(`family:${req.family._id}`).emit('family:sharing', { userId: String(req.user._id), sharing: val }); } catch (_) {}
  res.json({ ok: true, shareLocation: val });
}));

router.post('/:familyId/leave', loadFamily(), asyncH(async (req, res) => {
  if (req.role === 'owner') {
    if (req.family.memberIds.length > 1) {
      return res.status(400).json({ error: 'Transfer ownership to another member before leaving' });
    }
    await Invitation.deleteMany({ familyId: req.family._id });
    await Family.deleteOne({ _id: req.family._id });
    return res.json({ ok: true, familyDeleted: true });
  }
  await Family.updateOne(
    { _id: req.family._id },
    { $pull: { memberIds: req.user._id, adminIds: req.user._id, memberInfo: { userId: req.user._id } } }
  );
  res.json({ ok: true });
}));

module.exports = router;