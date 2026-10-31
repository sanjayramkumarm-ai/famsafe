const jwt = require('jsonwebtoken');
const { JWT_SECRET, MAX_MEMBERS } = require('../config/env');
const User = require('../models/User');
const Family = require('../models/Family');

function auth(req, res, next) {
  const header = req.headers.authorization || '';
  const token = header.startsWith('Bearer ') ? header.slice(7) : null;
  if (!token) return res.status(401).json({ error: 'Authentication required' });
  try {
    const payload = jwt.verify(token, JWT_SECRET);
    req.userId = payload.sub;
    next();
  } catch {
    return res.status(401).json({ error: 'Invalid or expired token' });
  }
}

async function loadUser(req, res, next) {
  try {
    const user = await User.findById(req.userId);
    if (!user || user.accountStatus !== 'active') return res.status(401).json({ error: 'Account unavailable' });
    req.user = user;
    next();
  } catch (e) { next(e); }
}

// NEVER trust a client-supplied familyId — verify membership server-side.
function requireFamily(param = 'familyId', mustBeManager = false) {
  return async (req, res, next) => {
    try {
      const fid = req.params[param] || req.query[param] || (req.body && req.body[param]);
      if (!/^[a-f0-9]{24}$/i.test(String(fid || ''))) return res.status(400).json({ error: 'Family id required' });
      const family = await Family.findById(fid);
      if (!family) return res.status(404).json({ error: 'Family not found' });
      const isMember = family.memberIds.some((id) => id.equals(req.user._id));
      if (!isMember) return res.status(403).json({ error: 'Not a member of this family' });
      if (mustBeManager && String(family.managerId) !== String(req.user._id)) {
        return res.status(403).json({ error: 'Family Manager permission required' });
      }
      req.family = family;
      next();
    } catch (e) { next(e); }
  };
}

module.exports = { auth, loadUser, requireFamily, MAX_MEMBERS };
