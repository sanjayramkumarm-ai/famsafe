const express = require('express');
const NotificationRecord = require('../models/NotificationRecord');
const JourneyNotification = require('../models/JourneyNotification');
const sms = require('../services/sms.provider');
const { cfg } = require('../config/trusted');
const { asyncH } = require('../utils/asyncHandler');

const router = express.Router();

// Twilio message status callback. Signed by Twilio; unsigned or bad requests are rejected.
// This is the ONLY place a record can become "delivered".
router.post('/twilio-sms', express.urlencoded({ extended: false }), asyncH(async (req, res) => {
  const c = cfg();
  if (!c.token || !c.publicUrl) return res.sendStatus(503);
  const ok = sms.verifySignature(`${c.publicUrl}/api/webhooks/twilio-sms`, req.body || {}, req.get('X-Twilio-Signature'));
  if (!ok) return res.sendStatus(403);

  const sid = String((req.body && req.body.MessageSid) || '');
  const st = String((req.body && req.body.MessageStatus) || '').toLowerCase();
  if (!sid) return res.sendStatus(400);

  if (st === 'delivered') {
    await NotificationRecord.updateOne({ providerRef: sid }, { $set: { status: 'delivered', errorCode: null } });
    await JourneyNotification.updateOne({ providerRef: sid }, { $set: { deliveryStatus: 'delivered', errorCode: null } });
  } else if (st === 'failed' || st === 'undelivered') {
    const code = String(req.body.ErrorCode || st);
    await NotificationRecord.updateOne({ providerRef: sid, status: { $ne: 'delivered' } }, { $set: { status: 'failed', errorCode: code } });
    await JourneyNotification.updateOne({ providerRef: sid, deliveryStatus: { $ne: 'delivered' } }, { $set: { deliveryStatus: 'failed', errorCode: code } });
  }
  res.sendStatus(204);
}));

module.exports = router;