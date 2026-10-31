process.env.NODE_ENV = 'test';
process.env.FAMSAFE_NOTIFY_MODE = 'sandbox';
delete process.env.FAMSAFE_PUBLIC_URL;

jest.mock('../src/services/sms.provider', () => ({
  otpConfigured: jest.fn(() => true),
  smsConfigured: jest.fn(() => true),
  startVerification: jest.fn(async () => ({ ok: true })),
  checkVerification: jest.fn(async (phone, code) => ({ ok: true, approved: code === '123456' })),
  sendSms: jest.fn(async () => ({ ok: true, sid: 'SMtest' })),
  verifySignature: jest.fn(() => true),
}));

const express = require('express');
const request = require('supertest');
const mongoose = require('mongoose');
const jwt = require('jsonwebtoken');
const { MongoMemoryServer } = require('mongodb-memory-server');
const { JWT_SECRET } = require('../src/config/env');
const User = require('../src/models/User');
const TrustedContact = require('../src/models/TrustedContact');
const TrustedAlert = require('../src/models/TrustedAlert');
const NotificationRecord = require('../src/models/NotificationRecord');
const TrustedSettings = require('../src/models/TrustedSettings');
const sms = require('../src/services/sms.provider');

jest.setTimeout(120000);

let mongod; let app; let seq = 0;

beforeAll(async () => {
  mongod = await MongoMemoryServer.create();
  await mongoose.connect(mongod.getUri());
  await Promise.all([TrustedContact.init(), TrustedAlert.init()]);
  app = express();
  app.use(express.json());
  app.use('/api/trusted-contacts', require('../src/routes/trustedContacts.routes'));
  app.use('/api/trusted-alerts', require('../src/routes/trustedAlert.routes'));
  app.use('/s', require('../src/routes/share.routes'));
  // eslint-disable-next-line no-unused-vars
  app.use((err, req, res, next) => res.status(500).json({ error: err.message }));
});
afterAll(async () => { await mongoose.disconnect(); if (mongod) await mongod.stop(); });
beforeEach(async () => {
  jest.clearAllMocks();
  process.env.FAMSAFE_NOTIFY_MODE = 'sandbox';
  delete process.env.FAMSAFE_PUBLIC_URL;
  await Promise.all([User, TrustedContact, TrustedAlert, NotificationRecord, TrustedSettings].map((m) => m.deleteMany({})));
});

async function makeUser(name) {
  seq += 1;
  const user = await User.create({ name, email: `t${seq}@test.io`, passwordHash: 'x', phoneNumber: '' });
  const token = jwt.sign({ sub: String(user._id) }, JWT_SECRET, { expiresIn: '1h' });
  return { user, token };
}
const as = (t) => ({ Authorization: `Bearer ${t}` });
const NUM_IN = '9876543210';
const NUM_GB1 = '7911123456';
const NUM_GB2 = '7400123456';
const add = (token, over = {}) => request(app).post('/api/trusted-contacts').set(as(token)).send({
  contactName: 'Asha Rao', relationship: 'Mother', countryCode: 'IN', phoneNumber: NUM_IN, emergencyPriority: 1, ...over,
});
const gb = (n) => ({ countryCode: 'GB', phoneNumber: n });
const markVerified = (id) => TrustedContact.updateOne({ _id: id }, { verificationStatus: 'verified', verifiedAt: new Date() });

describe('adding, editing, deleting', () => {
  test('adds a contact; phone is encrypted at rest and masked in lists', async () => {
    const { token } = await makeUser('Shara');
    const r = await add(token);
    expect(r.status).toBe(201);
    expect(r.body.contact.verificationStatus).toBe('unverified');
    expect(r.body.contact.phoneNumber).toBe('+919876543210');
    const list = await request(app).get('/api/trusted-contacts').set(as(token));
    expect(list.body.contacts).toHaveLength(1);
    expect(JSON.stringify(list.body)).not.toContain(NUM_IN);
    const raw = await TrustedContact.collection.findOne({});
    expect(JSON.stringify(raw)).not.toContain(NUM_IN);
  });

  test('edits fields; verification status cannot be edited directly', async () => {
    const { token } = await makeUser('Shara');
    const { body } = await add(token);
    const id = body.contact.id;
    const r = await request(app).patch(`/api/trusted-contacts/${id}`).set(as(token))
      .send({ contactName: 'Asha R', relationship: 'Friend', verificationStatus: 'verified' });
    expect(r.status).toBe(200);
    expect(r.body.contact.contactName).toBe('Asha R');
    expect(r.body.contact.relationship).toBe('Friend');
    expect(r.body.contact.verificationStatus).toBe('unverified');
  });

  test('changing the phone number resets verification', async () => {
    const { token } = await makeUser('Shara');
    const { body } = await add(token);
    await markVerified(body.contact.id);
    const r = await request(app).patch(`/api/trusted-contacts/${body.contact.id}`).set(as(token)).send(gb(NUM_GB1));
    expect(r.status).toBe(200);
    expect(r.body.contact.phoneNumber).toBe('+447911123456');
    expect(r.body.contact.verificationStatus).toBe('unverified');
  });

  test('deletes a contact', async () => {
    const { token } = await makeUser('Shara');
    const { body } = await add(token);
    expect((await request(app).delete(`/api/trusted-contacts/${body.contact.id}`).set(as(token))).status).toBe(200);
    expect((await request(app).get(`/api/trusted-contacts/${body.contact.id}`).set(as(token))).status).toBe(404);
  });

  test('rejects invalid phone numbers, names, relationships and emails', async () => {
    const { token } = await makeUser('Shara');
    expect((await add(token, { phoneNumber: '12345' })).status).toBe(400);
    expect((await add(token, { phoneNumber: '5876543210' })).status).toBe(400);
    expect((await add(token, { phoneNumber: 'abcdefghij' })).status).toBe(400);
    expect((await add(token, { countryCode: 'ZZ' })).status).toBe(400);
    expect((await add(token, { contactName: 'A' })).status).toBe(400);
    expect((await add(token, { relationship: 'Boss' })).status).toBe(400);
    expect((await add(token, { email: 'not-an-email' })).status).toBe(400);
  });

  test('accepts an optional email and Indian formats', async () => {
    const { token } = await makeUser('Shara');
    const r = await add(token, { email: 'Asha@Example.com', phoneNumber: '+91 98765 43210' });
    expect(r.status).toBe(201);
    expect(r.body.contact.email).toBe('asha@example.com');
  });
});

describe('duplicates and priority', () => {
  test('same number in different formats is a duplicate for the same user only', async () => {
    const a = await makeUser('A'); const b = await makeUser('B');
    expect((await add(a.token)).status).toBe(201);
    expect((await add(a.token, { phoneNumber: '+91 98765 43210' })).status).toBe(409);
    expect((await add(a.token, { phoneNumber: '09876543210' })).status).toBe(409);
    expect((await add(b.token)).status).toBe(201);
  });

  test('priority is validated and changeable', async () => {
    const { token } = await makeUser('A');
    expect((await add(token, { emergencyPriority: 0 })).status).toBe(400);
    expect((await add(token, { emergencyPriority: 6 })).status).toBe(400);
    const { body } = await add(token, { emergencyPriority: 3 });
    const r = await request(app).patch(`/api/trusted-contacts/${body.contact.id}`).set(as(token)).send({ emergencyPriority: 1 });
    expect(r.body.contact.emergencyPriority).toBe(1);
    expect((await request(app).patch(`/api/trusted-contacts/${body.contact.id}`).set(as(token)).send({ emergencyPriority: 9 })).status).toBe(400);
  });
});

describe('unauthorized access', () => {
  test('no token is rejected; another user cannot see, edit, delete or verify', async () => {
    const a = await makeUser('A'); const eve = await makeUser('Eve');
    const { body } = await add(a.token);
    const id = body.contact.id;
    expect((await request(app).get('/api/trusted-contacts')).status).toBe(401);
    expect((await request(app).get(`/api/trusted-contacts/${id}`).set(as(eve.token))).status).toBe(404);
    expect((await request(app).patch(`/api/trusted-contacts/${id}`).set(as(eve.token)).send({ contactName: 'Hacked' })).status).toBe(404);
    expect((await request(app).delete(`/api/trusted-contacts/${id}`).set(as(eve.token))).status).toBe(404);
    expect((await request(app).post(`/api/trusted-contacts/${id}/otp/send`).set(as(eve.token))).status).toBe(404);
    const list = await request(app).get('/api/trusted-contacts').set(as(eve.token));
    expect(list.body.contacts).toHaveLength(0);
    expect((await TrustedContact.findById(id)).contactName).toBe('Asha Rao');
  });
});

describe('OTP verification', () => {
  const send = (t, id) => request(app).post(`/api/trusted-contacts/${id}/otp/send`).set(as(t));
  const verify = (t, id, code) => request(app).post(`/api/trusted-contacts/${id}/otp/verify`).set(as(t)).send({ code });

  test('send, wrong code, then right code verifies', async () => {
    const { token } = await makeUser('A');
    const { body } = await add(token); const id = body.contact.id;
    const s = await send(token, id);
    expect(s.status).toBe(200);
    expect(sms.startVerification).toHaveBeenCalledTimes(1);
    expect((await TrustedContact.findById(id)).verificationStatus).toBe('pending');
    const bad = await verify(token, id, '000000');
    expect(bad.status).toBe(400);
    expect(bad.body.attemptsLeft).toBe(4);
    expect((await TrustedContact.findById(id)).verificationStatus).toBe('pending');
    const good = await verify(token, id, '123456');
    expect(good.status).toBe(200);
    expect(good.body.contact.verificationStatus).toBe('verified');
  });

  test('cannot verify without requesting a code first', async () => {
    const { token } = await makeUser('A');
    const { body } = await add(token);
    expect((await verify(token, body.contact.id, '123456')).status).toBe(410);
    expect((await TrustedContact.findById(body.contact.id)).verificationStatus).toBe('unverified');
  });

  test('resend is rate limited', async () => {
    const { token } = await makeUser('A');
    const { body } = await add(token);
    expect((await send(token, body.contact.id)).status).toBe(200);
    const again = await send(token, body.contact.id);
    expect(again.status).toBe(429);
    expect(sms.startVerification).toHaveBeenCalledTimes(1);
  });

  test('maximum verification attempts, even with the right code afterwards', async () => {
    const { token } = await makeUser('A');
    const { body } = await add(token); const id = body.contact.id;
    await send(token, id);
    for (let i = 0; i < 5; i += 1) expect((await verify(token, id, '000000')).status).toBe(400);
    expect((await verify(token, id, '123456')).status).toBe(429);
    expect((await TrustedContact.findById(id)).verificationStatus).toBe('pending');
  });

  test('expired code is rejected', async () => {
    const { token } = await makeUser('A');
    const { body } = await add(token); const id = body.contact.id;
    await send(token, id);
    await TrustedContact.updateOne({ _id: id }, { otpExpiresAt: new Date(Date.now() - 1000) });
    expect((await verify(token, id, '123456')).status).toBe(410);
  });

  test('provider not configured shows setup-required, never success', async () => {
    const { token } = await makeUser('A');
    const { body } = await add(token);
    sms.otpConfigured.mockReturnValueOnce(false);
    const s = await send(token, body.contact.id);
    expect(s.status).toBe(503);
    expect(s.body.setupRequired).toBe(true);
    expect((await TrustedContact.findById(body.contact.id)).verificationStatus).toBe('unverified');
  });

  test('provider failure does not mark the contact pending', async () => {
    const { token } = await makeUser('A');
    const { body } = await add(token);
    sms.startVerification.mockResolvedValueOnce({ ok: false, status: 500 });
    expect((await send(token, body.contact.id)).status).toBe(502);
    expect((await TrustedContact.findById(body.contact.id)).verificationStatus).toBe('unverified');
  });
});

describe('SOS integration', () => {
  const sos = (t, body = {}) => request(app).post('/api/trusted-alerts').set(as(t)).send(body);

  async function seed(token) {
    const a = (await add(token, { contactName: 'Second', emergencyPriority: 2, ...gb(NUM_GB1) })).body.contact;
    const b = (await add(token, { contactName: 'First', emergencyPriority: 1 })).body.contact;
    const c = (await add(token, { contactName: 'Unverified', emergencyPriority: 1, ...gb(NUM_GB2) })).body.contact;
    const d = (await add(token, { contactName: 'Muted', emergencyPriority: 1, countryCode: 'IN', phoneNumber: '9123456780', receiveSosAlerts: false })).body.contact;
    return { a, b, c, d };
  }

  test('no recipients: nothing is sent and the response says so', async () => {
    const { token } = await makeUser('A');
    const r = await sos(token);
    expect(r.status).toBe(200);
    expect(r.body.noRecipients).toBe(true);
    expect(await TrustedAlert.countDocuments()).toBe(0);
  });

  test('only verified contacts with SOS on are chosen, ordered by priority; sandbox sends nothing', async () => {
    const { token } = await makeUser('A');
    const { a, b, d } = await seed(token);
    await Promise.all([markVerified(a.id), markVerified(b.id), markVerified(d.id)]);
    const r = await sos(token);
    expect(r.status).toBe(201);
    expect(r.body.results.map((x) => x.name)).toEqual(['First', 'Second']);
    expect(r.body.results.every((x) => x.status === 'sandbox' && x.confirmedDelivered === false)).toBe(true);
    expect(sms.sendSms).not.toHaveBeenCalled();
    expect(await NotificationRecord.countDocuments({ alertId: r.body.alert.id })).toBe(2);
  });

  test('live mode: a provider failure is recorded as failed and nothing is claimed delivered', async () => {
    process.env.FAMSAFE_NOTIFY_MODE = 'live';
    const { token } = await makeUser('A');
    const { a, b } = await seed(token);
    await Promise.all([markVerified(a.id), markVerified(b.id)]);
    sms.sendSms.mockResolvedValueOnce({ ok: false, status: 500, code: 'boom' }).mockResolvedValueOnce({ ok: true, sid: 'SM123' });
    const r = await sos(token);
    expect(r.body.results.map((x) => x.status)).toEqual(['failed', 'sent']);
    expect(r.body.results.some((x) => x.status === 'delivered')).toBe(false);
  });

  test('no location link without consent', async () => {
    const { token } = await makeUser('A');
    const { b } = await seed(token);
    await markVerified(b.id);
    const r = await sos(token, { latitude: 13.08, longitude: 80.27 });
    expect(r.body.locationLinkIncluded).toBe(false);
    expect(r.body.preview).not.toContain('/s/');
    const alert = await TrustedAlert.findById(r.body.alert.id);
    expect(alert.latitude).toBeNull();
  });

  test('with consent: link works, then cancel revokes it', async () => {
    const { token } = await makeUser('A');
    const { b } = await seed(token);
    await markVerified(b.id);
    expect((await request(app).put('/api/trusted-contacts/settings').set(as(token)).send({ shareLocationInSos: true })).status).toBe(200);
    const r = await sos(token, { latitude: 13.08, longitude: 80.27, accuracy: 10 });
    expect(r.body.locationLinkIncluded).toBe(true);
    const tok = /\/s\/([A-Za-z0-9_-]+)/.exec(r.body.preview)[1];
    const ok = await request(app).get(`/s/${tok}`);
    expect(ok.status).toBe(200);
    expect(ok.text).toContain('openstreetmap');
    const stored = await TrustedAlert.findById(r.body.alert.id);
    expect(stored.shareTokenHash).not.toContain(tok);

    const c = await request(app).post(`/api/trusted-alerts/${r.body.alert.id}/cancel`).set(as(token));
    expect(c.status).toBe(200);
    expect((await request(app).get(`/s/${tok}`)).status).toBe(410);
    expect((await request(app).post(`/api/trusted-alerts/${r.body.alert.id}/cancel`).set(as(token))).status).toBe(409);
  });

  test('expired link and bogus tokens are gone', async () => {
    const { token } = await makeUser('A');
    const { b } = await seed(token);
    await markVerified(b.id);
    await request(app).put('/api/trusted-contacts/settings').set(as(token)).send({ shareLocationInSos: true });
    const r = await sos(token, { latitude: 13.08, longitude: 80.27 });
    const tok = /\/s\/([A-Za-z0-9_-]+)/.exec(r.body.preview)[1];
    await TrustedAlert.updateOne({}, { shareExpiresAt: new Date(Date.now() - 1000) });
    expect((await request(app).get(`/s/${tok}`)).status).toBe(410);
    expect((await request(app).get('/s/not-a-real-token')).status).toBe(410);
  });

  test("another user cannot cancel or read someone else's alert", async () => {
    const a = await makeUser('A'); const eve = await makeUser('Eve');
    const { b } = await seed(a.token);
    await markVerified(b.id);
    const r = await sos(a.token);
    expect((await request(app).post(`/api/trusted-alerts/${r.body.alert.id}/cancel`).set(as(eve.token))).status).toBe(404);
    expect((await request(app).get(`/api/trusted-alerts/${r.body.alert.id}`).set(as(eve.token))).status).toBe(404);
    const mine = await request(app).get(`/api/trusted-alerts/${r.body.alert.id}`).set(as(a.token));
    expect(mine.status).toBe(200);
    expect(mine.body.notifications[0].contactName).toBe('First');
  });
});