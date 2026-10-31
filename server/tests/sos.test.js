process.env.NODE_ENV = 'test';
process.env.FAMSAFE_NOTIFY_MODE = 'sandbox';
delete process.env.FAMSAFE_PUBLIC_URL;

jest.mock('../src/services/sms.provider', () => ({
  otpConfigured: jest.fn(() => true),
  smsConfigured: jest.fn(() => true),
  startVerification: jest.fn(async () => ({ ok: true })),
  checkVerification: jest.fn(async () => ({ ok: true, approved: true })),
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
const SosLocation = require('../src/models/SosLocation');
const SosAudit = require('../src/models/SosAudit');
const sms = require('../src/services/sms.provider');

jest.setTimeout(120000);

let mongod; let app; let seq = 0;

beforeAll(async () => {
  mongod = await MongoMemoryServer.create();
  await mongoose.connect(mongod.getUri());
  await Promise.all([TrustedContact.init(), TrustedAlert.init(), SosLocation.init()]);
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
  await Promise.all([User, TrustedContact, TrustedAlert, NotificationRecord, TrustedSettings, SosLocation, SosAudit].map((m) => m.deleteMany({})));
});

async function makeUser(name) {
  seq += 1;
  const user = await User.create({ name, email: `s${seq}@test.io`, passwordHash: 'x', phoneNumber: '' });
  const token = jwt.sign({ sub: String(user._id) }, JWT_SECRET, { expiresIn: '1h' });
  return { user, token };
}
const as = (t) => ({ Authorization: `Bearer ${t}` });
const base = '/api/trusted-alerts';
const sos = (t, body = {}) => request(app).post(base).set(as(t)).send(body);
const getA = (t, id) => request(app).get(`${base}/${id}`).set(as(t));
const post = (t, path, body = {}) => request(app).post(`${base}${path}`).set(as(t)).send(body);

async function verifiedContact(token, over = {}) {
  const r = await request(app).post('/api/trusted-contacts').set(as(token)).send({
    contactName: 'First', relationship: 'Mother', countryCode: 'IN', phoneNumber: '9876543210', emergencyPriority: 1, ...over,
  });
  await TrustedContact.updateOne({ _id: r.body.contact.id }, { verificationStatus: 'verified', verifiedAt: new Date() });
  return r.body.contact;
}
const enableShare = (t) => request(app).put('/api/trusted-contacts/settings').set(as(t)).send({ shareLocationInSos: true });
const tokenFrom = (preview) => /\/s\/([A-Za-z0-9_-]+)/.exec(preview)[1];

describe('activation', () => {
  test('creates an active alert, notifies verified contacts, writes an audit record', async () => {
    const u = await makeUser('A'); await verifiedContact(u.token);
    const r = await sos(u.token, { latitude: 13.08, longitude: 80.27, accuracy: 12 });
    expect(r.status).toBe(201);
    expect(r.body.alert.status).toBe('active');
    expect(r.body.alert.locationAvailable).toBe(true);
    expect(r.body.locationLinkIncluded).toBe(false); // no consent given
    expect(r.body.results).toHaveLength(1);
    expect(r.body.results[0]).toMatchObject({ status: 'sandbox', confirmedDelivered: false });
    expect(sms.sendSms).not.toHaveBeenCalled();
    const acts = (await SosAudit.find({ alertId: r.body.alert.id })).map((x) => x.action);
    expect(acts).toContain('sos_created');
    expect(JSON.stringify(await SosAudit.find({}))).not.toContain('13.08');
  });

  test('no verified contacts: nothing is created or sent, and the response says so', async () => {
    const u = await makeUser('A');
    const r = await sos(u.token, { latitude: 1, longitude: 1 });
    expect(r.status).toBe(200);
    expect(r.body.noRecipients).toBe(true);
    expect(await TrustedAlert.countDocuments()).toBe(0);
    expect(sms.sendSms).not.toHaveBeenCalled();
  });

  test('GPS unavailable still activates and says location is unavailable', async () => {
    const u = await makeUser('A'); await verifiedContact(u.token);
    await enableShare(u.token);
    const r = await sos(u.token); // no coordinates
    expect(r.status).toBe(201);
    expect(r.body.alert.locationAvailable).toBe(false);
    expect(r.body.locationLinkIncluded).toBe(false);
    expect(r.body.preview).toMatch(/No location available/);
    expect(await SosLocation.countDocuments()).toBe(0);
  });

  test('invalid coordinates are treated as no location', async () => {
    const u = await makeUser('A'); await verifiedContact(u.token);
    const r = await sos(u.token, { latitude: 999, longitude: 'x' });
    expect(r.status).toBe(201);
    expect(r.body.alert.locationAvailable).toBe(false);
  });
});

describe('duplicate protection', () => {
  test('a second SOS returns the existing alert and sends nothing new', async () => {
    const u = await makeUser('A'); await verifiedContact(u.token);
    const first = await sos(u.token);
    const second = await sos(u.token);
    expect(second.status).toBe(409);
    expect(second.body.duplicate).toBe(true);
    expect(second.body.alert.id).toBe(first.body.alert.id);
    expect(await TrustedAlert.countDocuments({ status: 'active' })).toBe(1);
    expect(await NotificationRecord.countDocuments({ kind: 'alert' })).toBe(1);
  });

  test('two simultaneous requests create exactly one alert', async () => {
    const u = await makeUser('A'); await verifiedContact(u.token);
    const [a, b] = await Promise.all([sos(u.token), sos(u.token)]);
    expect([a.status, b.status].sort()).toEqual([201, 409]);
    expect(await TrustedAlert.countDocuments({ status: 'active' })).toBe(1);
    expect(await NotificationRecord.countDocuments({ kind: 'alert' })).toBe(1);
  });
});

describe('notification delivery records', () => {
  test('live mode success is "sent", never "delivered"', async () => {
    process.env.FAMSAFE_NOTIFY_MODE = 'live';
    const u = await makeUser('A'); await verifiedContact(u.token);
    const r = await sos(u.token);
    expect(r.body.results[0]).toMatchObject({ status: 'sent', confirmedDelivered: false });
    const rec = await NotificationRecord.findOne({ alertId: r.body.alert.id });
    expect(rec.status).toBe('sent');
    expect(rec.providerRef).toBe('SMtest');
  });

  test('live mode provider failure is recorded as failed and the alert still exists', async () => {
    process.env.FAMSAFE_NOTIFY_MODE = 'live';
    const u = await makeUser('A'); await verifiedContact(u.token);
    sms.sendSms.mockResolvedValueOnce({ ok: false, status: 500, code: 'boom' });
    const r = await sos(u.token);
    expect(r.status).toBe(201);
    expect(r.body.results[0].status).toBe('failed');
    expect((await NotificationRecord.findOne({ alertId: r.body.alert.id })).errorCode).toBe('boom');
    expect((await TrustedAlert.findById(r.body.alert.id)).status).toBe('active');
  });

  test('live mode without SMS configured is "not_configured"', async () => {
    process.env.FAMSAFE_NOTIFY_MODE = 'live';
    const u = await makeUser('A'); await verifiedContact(u.token);
    sms.smsConfigured.mockReturnValueOnce(false);
    const r = await sos(u.token);
    expect(r.body.results[0].status).toBe('not_configured');
  });
});

describe('cancel and resolve', () => {
  test('cancel keeps the record, removes coordinates, revokes the link and notifies', async () => {
    const u = await makeUser('A'); await verifiedContact(u.token); await enableShare(u.token);
    const r = await sos(u.token, { latitude: 13.08, longitude: 80.27 });
    const tok = tokenFrom(r.body.preview);
    expect(await SosLocation.countDocuments()).toBe(1);
    expect((await request(app).get(`/s/${tok}`)).status).toBe(200);

    const c = await post(u.token, `/${r.body.alert.id}/cancel`);
    expect(c.status).toBe(200);
    const stored = await TrustedAlert.findById(r.body.alert.id);
    expect(stored.status).toBe('cancelled');
    expect(stored.cancelledAt).toBeTruthy();
    expect(await SosLocation.countDocuments()).toBe(0);
    expect((await request(app).get(`/s/${tok}`)).status).toBe(410);
    expect(await NotificationRecord.countDocuments({ alertId: r.body.alert.id, kind: 'cancel' })).toBe(1);
    expect((await SosAudit.find({ alertId: r.body.alert.id })).map((x) => x.action)).toContain('sos_cancelled');
    expect((await post(u.token, `/${r.body.alert.id}/cancel`)).status).toBe(409);
    expect((await sos(u.token)).status).toBe(201); // a new alert is allowed after the old one ended
    expect(await TrustedAlert.countDocuments()).toBe(2); // history preserved
  });

  test('resolve ("I am safe") ends the alert and records resolvedAt', async () => {
    const u = await makeUser('A'); await verifiedContact(u.token);
    const r = await sos(u.token);
    const x = await post(u.token, `/${r.body.alert.id}/resolve`);
    expect(x.status).toBe(200);
    const stored = await TrustedAlert.findById(r.body.alert.id);
    expect(stored.status).toBe('resolved');
    expect(stored.resolvedAt).toBeTruthy();
  });
});

describe('location sharing session', () => {
  test('owner updates move the shared position; bad coordinates are rejected', async () => {
    const u = await makeUser('A'); await verifiedContact(u.token); await enableShare(u.token);
    const r = await sos(u.token, { latitude: 13.08, longitude: 80.27 });
    const tok = tokenFrom(r.body.preview);
    const up = await post(u.token, `/${r.body.alert.id}/location`, { latitude: 13.1, longitude: 80.3, accuracy: 8 });
    expect(up.status).toBe(200);
    expect((await request(app).get(`/s/${tok}`)).text).toContain('13.10000');
    expect((await post(u.token, `/${r.body.alert.id}/location`, { latitude: 200, longitude: 0 })).status).toBe(400);
    const stored = await TrustedAlert.findById(r.body.alert.id);
    expect(stored.shareTokenHash).not.toContain(tok);
  });

  test('an expired session rejects updates and the link', async () => {
    const u = await makeUser('A'); await verifiedContact(u.token); await enableShare(u.token);
    const r = await sos(u.token, { latitude: 13.08, longitude: 80.27 });
    const tok = tokenFrom(r.body.preview);
    await TrustedAlert.updateOne({}, { shareExpiresAt: new Date(Date.now() - 1000) });
    expect((await post(u.token, `/${r.body.alert.id}/location`, { latitude: 13, longitude: 80 })).status).toBe(410);
    expect((await request(app).get(`/s/${tok}`)).status).toBe(410);
    expect((await getA(u.token, r.body.alert.id)).body.alert.sharing.active).toBe(false);
  });

  test('stop sharing revokes access but the alert stays active', async () => {
    const u = await makeUser('A'); await verifiedContact(u.token); await enableShare(u.token);
    const r = await sos(u.token, { latitude: 13.08, longitude: 80.27 });
    const tok = tokenFrom(r.body.preview);
    expect((await post(u.token, `/${r.body.alert.id}/stop-sharing`)).status).toBe(200);
    expect((await request(app).get(`/s/${tok}`)).status).toBe(410);
    expect((await post(u.token, `/${r.body.alert.id}/location`, { latitude: 13, longitude: 80 })).status).toBe(410);
    expect(await SosLocation.countDocuments()).toBe(0);
    expect((await TrustedAlert.findById(r.body.alert.id)).status).toBe('active');
    expect((await post(u.token, `/${r.body.alert.id}/stop-sharing`)).status).toBe(409);
  });
});

describe('restore and history', () => {
  test('/active returns the running alert, then null after it ends', async () => {
    const u = await makeUser('A'); await verifiedContact(u.token);
    const r = await sos(u.token);
    const act = await request(app).get(`${base}/active`).set(as(u.token));
    expect(act.body.alert.id).toBe(r.body.alert.id);
    expect(act.body.notifications).toHaveLength(1);
    await post(u.token, `/${r.body.alert.id}/cancel`);
    expect((await request(app).get(`${base}/active`).set(as(u.token))).body.alert).toBeNull();
  });

  test('history lists newest first and includes cancelled alerts', async () => {
    const u = await makeUser('A'); await verifiedContact(u.token);
    const one = await sos(u.token);
    await post(u.token, `/${one.body.alert.id}/cancel`);
    const two = await sos(u.token);
    const h = await request(app).get(base).set(as(u.token));
    expect(h.body.alerts.map((a) => a.id)).toEqual([two.body.alert.id, one.body.alert.id]);
    expect(h.body.alerts[1].status).toBe('cancelled');
  });
});

describe('unauthorized access', () => {
  test('no token is rejected everywhere', async () => {
    expect((await request(app).post(base).send({})).status).toBe(401);
    expect((await request(app).get(`${base}/active`)).status).toBe(401);
    expect((await request(app).get(base)).status).toBe(401);
  });

  test("another user cannot read, cancel, resolve, stop or update someone else's alert", async () => {
    const a = await makeUser('A'); const eve = await makeUser('Eve');
    await verifiedContact(a.token); await enableShare(a.token);
    const r = await sos(a.token, { latitude: 13.08, longitude: 80.27 });
    const id = r.body.alert.id;
    expect((await getA(eve.token, id)).status).toBe(404);
    expect((await post(eve.token, `/${id}/cancel`)).status).toBe(404);
    expect((await post(eve.token, `/${id}/resolve`)).status).toBe(404);
    expect((await post(eve.token, `/${id}/stop-sharing`)).status).toBe(404);
    expect((await post(eve.token, `/${id}/location`, { latitude: 1, longitude: 1 })).status).toBe(404);
    expect((await request(app).get(`${base}/active`).set(as(eve.token))).body.alert).toBeNull();
    expect((await request(app).get(base).set(as(eve.token))).body.alerts).toHaveLength(0);
    expect((await getA(a.token, 'not-an-id')).status).toBe(400);
    expect((await TrustedAlert.findById(id)).status).toBe('active');
  });
});