let ioInstance = null;
const jwt = require('jsonwebtoken');
const { JWT_SECRET } = require('../config/env');
const Family = require('../models/Family');
const rateBuckets = new Map(); // simple per-socket rate limit

function initSockets(server) {
  const { Server } = require('socket.io');
  ioInstance = new Server(server, { cors: { origin: process.env.CLIENT_ORIGIN || '*' } });

ioInstance.use((socket, next) => {
    const token = socket.handshake.auth?.token;
    if (!token) return next(new Error('Authentication required'));
    try {
      const payload = jwt.verify(token, JWT_SECRET);
      socket.userId = payload.sub;
      next();
    } catch { next(new Error('Invalid token')); }
  });

ioInstance.on('connection', (socket) => {
    socket.join(`user:${socket.userId}`);

// Client must request family rooms; server verifies membership before joining.
    socket.on('family:join', async (familyId, ack) => {
      try {
        const family = await Family.findById(familyId);
        if (!family || !family.memberIds.some((id) => String(id) === socket.userId)) {
          return ack?.({ ok: false, error: 'Not a member of this family' });
        }
        socket.join(`family:${familyId}`);
        ack?.({ ok: true });
      } catch { ack?.({ ok: false, error: 'Join failed' }); }
    });

// Live location push from mobile — rate limited to 1 per 5 seconds
    socket.on('location:update', async (data, ack) => {
      const now = Date.now();
      const last = rateBuckets.get(socket.id) || 0;
      if (now - last < 5000) return ack?.({ ok: false, error: 'Rate limited' });
      rateBuckets.set(socket.id, now);
      // Persist via REST normally; here we only broadcast if payload is valid
      if (typeof data?.latitude !== 'number' || typeof data?.longitude !== 'number') {
        return ack?.({ ok: false, error: 'Invalid payload' });
      }
      // Locations are accepted only through POST /api/locations, where consent and family checks live.
      return ack?.({ ok: false, error: 'Use the REST API to send locations' });
      socket.to(`family:${data.familyId}`).emit('family:location', {
        userId: socket.userId, latitude: data.latitude, longitude: data.longitude,
        accuracy: data.accuracy || null, recordedAt: new Date().toISOString(),
      });
      ack?.({ ok: true });
    });

socket.on('disconnect', () => rateBuckets.delete(socket.id));
  });

return ioInstance;
}

module.exports = function io() {
  if (!ioInstance) throw new Error('Socket.IO not initialised');
  return ioInstance;
};
module.exports.initSockets = initSockets;
module.exports.leaveFamily = function leaveFamily(userId, familyId) {
  if (!ioInstance) return;
  try {
    ioInstance.in(`user:${userId}`).socketsLeave(`family:${familyId}`);
    ioInstance.to(`user:${userId}`).emit('family:removed', { familyId: String(familyId) });
    ioInstance.to(`family:${familyId}`).emit('family:sharing', { userId: String(userId), sharing: false });
  } catch (_) { /* older socket.io: REST checks still protect the data */ }
};
