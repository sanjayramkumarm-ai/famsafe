process.env.NODE_ENV = 'test';
process.env.FAMSAFE_NOTIFY_MODE = 'sandbox';
delete process.env.FAMSAFE_PUBLIC_URL;

jest.mock('../src/services/sms.provider', () => ({
  otpConfigured: jest.fn(() => true),
  smsConfigured: jest.fn(() => true),
  startVerification: jest.fn(async () => ({ ok: true })),
  checkVerification: jest.fn(async () => ({ ok: true, approved: true })),
  sendSms: jest.fn(async () => ({ ok: true, sid: 'SMj1' })),
  verifySignature: jest.fn(() => true),
}));
global.fetch = jest.fn();

const express = require('express');
const request = require('supertest');
const mongoose = require('mongoose');
const jwt = require('jsonwebtoken');
const { MongoMemoryServer } = require('mongodb-memory-server');
const { JWT_SECRET } = require('../src/config/env');
const User = require('../src/models/User');
const TrustedContact = require('../src/models/TrustedContact');
const Journey = require('../src/models/Journey');
const JourneyLocation = require('../src/models/JourneyLocation');
const JourneyContact = require('../src/models/JourneyContact');
const JourneyNotification = require('../src/models/JourneyNotification');
const sms = require('../src/services/sms.provider');
const svc = require('../src/services/journey.service');

jest.setTimeout(120000);

let mongod; let app; let seq = 0; let phoneSeq = 0;

beforeAll(async () => {
  mongod = await MongoMemoryServer.create();
  await mongoose.connect(mongod.getUri());
  await Promise.all([Journey.init(), JourneyContact.init(), TrustedContact.init()]);
  app = express();
  app.use(express.json());
  app.use('/api/journeys', require('../src/routes/journey.routes'));
  app.use('/j', require('../src/routes/journeyShare.routes'));
  // eslint-disable-next-line no-unused-vars
  app.use((err, req, res, next) => res.status(500).json({ error: err.message }));
});
afterAll(async () => { await mongoose.disconnect(); if (mongod) await mongod.stop(); });
beforeEach(async () => {
  jest.clearAllMocks();
  global.fetch.mockReset();
  process.env.FAMSAFE_NOTIFY_MODE = 'sandbox';
  delete process.env.FAMSAFE_PUBLIC_URL;
  await Promise.all([User, TrustedContact, Journey, JourneyLocation, JourneyContact, JourneyNotification].map((m) => m.deleteMany({})));
});

async function makeUser(name) {
  seq += 1;
  const user = await User.create({ name, email: `j${seq}@test.io`, passwordHash: 'x', phoneNumber: '' });
  const token = jwt.sign({ sub: String(user._id) }, JWT_SECRET, { expiresIn: '1h' });
  return { user, token };
}
async function contact(user, name = 'Asha', verified = true) {
  phoneSeq += 1;
  const c = new TrustedContact({ userId: user._id, contactName: name, relationship: 'Friend', emergencyPriority: 1 });
  c.setPhone(`+9198765${String(10000 + phoneSeq)}`, 'IN');
  c.verificationStatus = verified ? 'verified' : 'unverified';
  await c.save();
  return c;
}
const as = (t) => ({ Authorization: `Bearer ${t}` });
const api = '/api/journeys';
const body = (over = {}) => ({
  destinationName: 'Anna Nagar', destination: { latitude: 13.085, longitude: 80.21 },
  start: { latitude: 13.0, longitude: 80.2, accuracy: 10 },
  expectedArrival: new Date(Date.now() + 3600e3).toISOString(), contactIds: [], consent: true, ...over,
});
const startJ = (t, over) => request(app).post(api).set(as(t)).send(body(over));
const post = (t, path, b = {}) => request(app).post(`${api}${path}`).set(as(t)).send(b);
const tokenOf = (r, i = 0) => /\/j\/([A-Za-z0-9_-]+)/.exec(r.body.shareLinks[i].url)[1];
const ok = (b) => ({ ok: true, status: 200, json: async () => b });

describe('destination search and routing', () => {
  test('search maps provider results, sends a User-Agent, and caches', async () => {
    global.fetch.mockResolvedValueOnce(ok([{ place_id: 7, name: 'Marina Beach', display_name: 'Marina Beach, Chennai, India', lat: '13.05', lon: '80.28' }]));
    const t = (await makeUser('A')).token;
    const r = await request(app).get(`${api}/search?q=Marina%20Beach`).set(as(t));
    expect(r.status).toBe(200);
    expect(r.body.results[0]).toMatchObject({ name: 'Marina Beach', latitude: 13.05, longitude: 80.28 });
    expect(global.fetch.mock.calls[0][0]).toContain('/search?');
    expect(global.fetch.mock.calls[0][1].headers['User-Agent']).toBeTruthy();
    await request(app).get(`${api}/search?q=Marina%20Beach`).set(as(t));
    expect(global.fetch).toHaveBeenCalledTimes(1);
  });

  test('short queries are rejected without calling the provider; failures are reported', async () => {
    const t = (await makeUser('A')).token;
    expect((await request(app).get(`${api}/search?q=ab`).set(as(t))).status).toBe(400);
    expect(global.fetch).not.toHaveBeenCalled();
    global.fetch.mockResolvedValueOnce({ ok: false, status: 500, json: async () => ({}) });
    expect((await request(app).get(`${api}/search?q=Failing%20Place`).set(as(t))).status).toBe(502);
    global.fetch.mockRejectedValueOnce(new Error('offline'));
    expect((await request(app).get(`${api}/search?q=Offline%20Place`).set(as(t))).status).toBe(502);
    global.fetch.mockResolvedValueOnce({ ok: false, status: 429, json: async () => ({}) });
    expect((await request(app).get(`${api}/search?q=Busy%20Place`).set(as(t))).status).toBe(429);
  });

  test('route returns only the distance and duration the router gave', async () => {
    global.fetch.mockResolvedValueOnce(ok({
      code: 'Ok',
      routes: [
        { distance: 12345.6, duration: 900.2, geometry: { coordinates: [[80.2, 13.0], [80.21, 13.085]] } },
        { distance: 15000, duration: 1100, geometry: { coordinates: [[80.2, 13.0], [80.205, 13.04], [80.21, 13.085]] } },
      ],
    }));
    const t = (await makeUser('A')).token;
    const r = await request(app).get(`${api}/route?fromLat=13.0&fromLon=80.2&toLat=13.085&toLon=80.21`).set(as(t));
    expect(r.status).toBe(200);
    expect(r.body.routes).toHaveLength(2);
    expect(r.body.routes[0]).toMatchObject({ distanceM: 12345.6, durationS: 900.2, points: [[13.0, 80.2], [13.085, 80.21]] });
    expect(global.fetch.mock.calls[0][0]).toContain('80.2,13;80.21,13.085');
  });

  test('no route, provider failure and bad input are reported honestly', async () => {
    const t = (await makeUser('A')).token;
    global.fetch.mockResolvedValueOnce(ok({ code: 'NoRoute' }));
    expect((await request(app).get(`${api}/route?fromLat=1&fromLon=1&toLat=2&toLon=2`).set(as(t))).status).toBe(404);
    global.fetch.mockResolvedValueOnce({ ok: false, status: 500, json: async () => ({}) });
    expect((await request(app).get(`${api}/route?fromLat=3&fromLon=3&toLat=4&toLon=4`).set(as(t))).status).toBe(502);
    expect((await request(app).get(`${api}/route?fromLat=x&fromLon=3&toLat=4&toLon=4`).set(as(t))).status).toBe(400);
    expect((await request(app).get(`${api}/route?fromLat=1&fromLon=1&toLat=5&toLon=5&profile=flying`).set(as(t))).status).toBe(400);
    expect((await request(app).get(`${api}/route?fromLat=1&fromLon=1&toLat=5&toLon=5`)).status).toBe(401);
  });
});

describe('starting a journey', () => {
  test('consent is required', async () => {
    const u = await makeUser('A');
    const r = await startJ(u.token, { consent: false });
    expect(r.status).toBe(400);
    expect(r.body.consentRequired).toBe(true);
    expect(await Journey.countDocuments()).toBe(0);
  });

  test('creates a journey with a unique code, per-contact links and honest sandbox records', async () => {
    const u = await makeUser('A'); const c = await contact(u.user);
    const r = await startJ(u.token, { contactIds: [String(c._id)], title: 'Evening commute' });
    expect(r.status).toBe(201);
    expect(r.body.journey.journeyCode).toMatch(/^JRN-[A-F0-9]{8}$/);
    expect(r.body.journey.status).toBe('active');
    expect(r.body.journey.sharingEnabled).toBe(true);
    expect(r.body.shareLinks[0].url).toContain('/j/');
    expect(r.body.results[0]).toMatchObject({ status: 'sandbox', confirmedDelivered: false });
    expect(sms.sendSms).not.toHaveBeenCalled();
    expect(await JourneyNotification.countDocuments({ notificationType: 'journey_started' })).toBe(1);
    expect(await JourneyLocation.countDocuments()).toBe(1);
    const stored = await JourneyContact.findOne();
    expect(stored.tokenHash).not.toContain(tokenOf(r));
  });

  test('works with no contacts: tracked, but nothing is shared or sent', async () => {
    const u = await makeUser('A');
    const r = await startJ(u.token);
    expect(r.status).toBe(201);
    expect(r.body.journey.sharingEnabled).toBe(false);
    expect(await JourneyNotification.countDocuments()).toBe(0);
  });

  test('validates coordinates, destination, arrival time and contacts', async () => {
    const a = await makeUser('A'); const b = await makeUser('B');
    const theirs = await contact(b.user);
    const unverified = await contact(a.user, 'Unv', false);
    expect((await startJ(a.token, { destination: { latitude: 999, longitude: 0 } })).status).toBe(400);
    expect((await startJ(a.token, { start: { latitude: 'x' } })).status).toBe(400);
    expect((await startJ(a.token, { destinationName: ' ' })).status).toBe(400);
    expect((await startJ(a.token, { expectedArrival: new Date(Date.now() - 1000).toISOString() })).status).toBe(400);
    expect((await startJ(a.token, { expectedArrival: new Date(Date.now() + 25 * 3600e3).toISOString() })).status).toBe(400);
    expect((await startJ(a.token, { contactIds: [String(theirs._id)] })).status).toBe(400);
    expect((await startJ(a.token, { contactIds: [String(unverified._id)] })).status).toBe(400);
    expect((await startJ(a.token, { contactIds: ['nope'] })).status).toBe(400);
    expect(await Journey.countDocuments()).toBe(0);
  });

  test('a destination at 0,0 is valid input (the old API rejected it)', async () => {
    const u = await makeUser('A');
    expect((await startJ(u.token, { destination: { latitude: 0, longitude: 0 } })).status).toBe(201);
  });

  test('a second journey is refused, even with simultaneous requests; allowed after the first ends', async () => {
    const u = await makeUser('A');
    const [x, y] = await Promise.all([startJ(u.token), startJ(u.token)]);
    expect([x.status, y.status].sort()).toEqual([201, 409]);
    expect(await Journey.countDocuments({ open: true })).toBe(1);
    const open = x.status === 201 ? x : y;
    expect((await post(u.token, `/${open.body.journey.id}/complete`)).status).toBe(200);
    expect((await startJ(u.token)).status).toBe(201);
  });
});

describe('live location', () => {
  test('updates the latest position, returns distance and arrival flag, and never ends the journey', async () => {
    const u = await makeUser('A');
    const s = await startJ(u.token);
    const id = s.body.journey.id;
    const far = await post(u.token, `/${id}/location`, { latitude: 13.04, longitude: 80.2, accuracy: 8 });
    expect(far.status).toBe(200);
    expect(far.body.withinArrivalRadius).toBe(false);
    expect(far.body.distanceToDestinationM).toBeGreaterThan(1000);
    const near = await post(u.token, `/${id}/location`, { latitude: 13.0851, longitude: 80.2101, accuracy: 8 });
    expect(near.body.withinArrivalRadius).toBe(true);
    const j = await Journey.findById(id);
    expect(j.open).toBe(true);
    expect(j.status).toBe('active');
    expect(j.lastLocation.latitude).toBeCloseTo(13.0851, 4);
  });

  test('route points are throttled and carry a retention expiry', async () => {
    const u = await makeUser('A');
    const id = (await startJ(u.token)).body.journey.id;
    await post(u.token, `/${id}/location`, { latitude: 13.01, longitude: 80.2 });
    expect(await JourneyLocation.countDocuments()).toBe(1); // too soon after the start point
    await Journey.updateOne({}, { 'lastLocation.recordedAt': new Date(Date.now() - 20000) });
    await post(u.token, `/${id}/location`, { latitude: 13.02, longitude: 80.2 });
    expect(await JourneyLocation.countDocuments()).toBe(2);
    const p = await JourneyLocation.findOne().sort({ recordedAt: -1 });
    expect(p.expiresAt.getTime()).toBeGreaterThan(Date.now() + 6 * 86400000);
  });

  test('rejects bad coordinates, other users and ended journeys', async () => {
    const a = await makeUser('A'); const eve = await makeUser('Eve');
    const id = (await startJ(a.token)).body.journey.id;
    expect((await post(a.token, `/${id}/location`, { latitude: 200, longitude: 0 })).status).toBe(400);
    expect((await post(eve.token, `/${id}/location`, { latitude: 1, longitude: 1 })).status).toBe(404);
    await post(a.token, `/${id}/complete`);
    expect((await post(a.token, `/${id}/location`, { latitude: 1, longitude: 1 })).status).toBe(410);
  });
});

describe('trusted contact sharing', () => {
  test('a contact link shows the latest location; per-contact revoke works; ending revokes the rest', async () => {
    const u = await makeUser('A'); const c1 = await contact(u.user, 'One'); const c2 = await contact(u.user, 'Two');
    const s = await startJ(u.token, { contactIds: [String(c1._id), String(c2._id)] });
    const id = s.body.journey.id;
    const t1 = tokenOf(s, 0); const t2 = tokenOf(s, 1);
    await post(u.token, `/${id}/location`, { latitude: 13.1, longitude: 80.3, accuracy: 9 });
    const page = await request(app).get(`/j/${t1}`);
    expect(page.status).toBe(200);
    expect(page.text).toContain('Anna Nagar');
    expect(page.text).toContain('13.10000');
    expect(page.headers['cache-control']).toBe('no-store');

    const rv = await post(u.token, `/${id}/revoke-sharing`, { contactId: String(s.body.shareLinks[0].contactId) });
    expect(rv.status).toBe(200);
    expect((await request(app).get(`/j/${t1}`)).status).toBe(410);
    expect((await request(app).get(`/j/${t2}`)).status).toBe(200);

    expect((await post(u.token, `/${id}/complete`, { arrived: true })).status).toBe(200);
    expect((await request(app).get(`/j/${t2}`)).status).toBe(410);
    expect((await Journey.findById(id)).lastLocation.latitude).toBeUndefined();
  });

  test('revoking everyone turns sharing off but the journey continues', async () => {
    const u = await makeUser('A'); const c = await contact(u.user);
    const s = await startJ(u.token, { contactIds: [String(c._id)] });
    const id = s.body.journey.id;
    const r = await post(u.token, `/${id}/revoke-sharing`);
    expect(r.body.remaining).toBe(0);
    const j = await Journey.findById(id);
    expect(j.sharingEnabled).toBe(false);
    expect(j.open).toBe(true);
    expect((await request(app).get(`/j/${tokenOf(s)}`)).status).toBe(410);
  });

  test('expired and bogus links are gone, and the API is private', async () => {
    const u = await makeUser('A'); const c = await contact(u.user);
    const s = await startJ(u.token, { contactIds: [String(c._id)] });
    await Journey.updateOne({}, { shareUntil: new Date(Date.now() - 1000) });
    expect((await request(app).get(`/j/${tokenOf(s)}`)).status).toBe(410);
    expect((await request(app).get('/j/not-a-real-token-at-all-123')).status).toBe(410);
    expect((await request(app).get(`${api}/${s.body.journey.id}`)).status).toBe(401);
  });
});

describe('notifications', () => {
  test('live mode: success is "sent" never "delivered"; failure and missing setup are recorded', async () => {
    process.env.FAMSAFE_NOTIFY_MODE = 'live';
    const u = await makeUser('A'); const c1 = await contact(u.user, 'One'); const c2 = await contact(u.user, 'Two');
    sms.sendSms.mockResolvedValueOnce({ ok: true, sid: 'SMa' }).mockResolvedValueOnce({ ok: false, status: 500, code: 'boom' });
    const r = await startJ(u.token, { contactIds: [String(c1._id), String(c2._id)] });
    const st = r.body.results.map((x) => x.status).sort();
    expect(st).toEqual(['failed', 'sent']);
    expect(r.body.results.some((x) => x.status === 'delivered' || x.confirmedDelivered)).toBe(false);
    expect(r.body.shareLinks[0].url).toBeNull(); // live mode without FAMSAFE_PUBLIC_URL: no link is invented
    expect(r.body.journey.status).toBe('active'); // a failed SMS never blocks the journey
  });

  test('ending notifies contacts; revoked contacts hear nothing; cancel says cancelled', async () => {
    const u = await makeUser('A'); const c1 = await contact(u.user, 'One'); const c2 = await contact(u.user, 'Two');
    const s = await startJ(u.token, { contactIds: [String(c1._id), String(c2._id)] });
    const id = s.body.journey.id;
    await post(u.token, `/${id}/revoke-sharing`, { contactId: String(c2._id) });
    const e = await post(u.token, `/${id}/complete`, { arrived: true });
    expect(e.body.results).toHaveLength(1);
    expect(await JourneyNotification.countDocuments({ journeyId: id, notificationType: 'journey_ended' })).toBe(1);
    const s2 = await startJ(u.token, { contactIds: [String(c1._id)] });
    await post(u.token, `/${s2.body.journey.id}/cancel`);
    expect(await JourneyNotification.countDocuments({ notificationType: 'journey_cancelled' })).toBe(1);
    expect((await Journey.findById(s2.body.journey.id)).status).toBe('cancelled');
    expect((await post(u.token, `/${s2.body.journey.id}/cancel`)).status).toBe(410);
  });
});

describe('safety timer, check-in and extension', () => {
  async function overdue(u, c) {
    const s = await startJ(u.token, { contactIds: [String(c._id)] });
    await Journey.updateOne({ _id: s.body.journey.id }, { expectedArrival: new Date(Date.now() - 30 * 60000) });
    return s.body.journey.id;
  }

  test('contacts are told once, after the grace period, in non-emergency wording', async () => {
    process.env.FAMSAFE_NOTIFY_MODE = 'live';
    const u = await makeUser('A'); const c = await contact(u.user);
    const id = await overdue(u, c);
    sms.sendSms.mockClear();
    const t1 = await svc.tick();
    expect(t1.overdue).toBe(1);
    expect((await Journey.findById(id)).status).toBe('missed_checkin');
    expect(sms.sendSms.mock.calls[0][1]).toMatch(/not an emergency/i);
    expect((await svc.tick()).overdue).toBe(0);
    expect(await JourneyNotification.countDocuments({ journeyId: id, notificationType: 'overdue' })).toBe(1);
  });

  test('nobody is notified inside the grace period or after the user checked in', async () => {
    const u = await makeUser('A'); const c = await contact(u.user);
    const s = await startJ(u.token, { contactIds: [String(c._id)] });
    await Journey.updateOne({}, { expectedArrival: new Date(Date.now() - 8 * 60000) }); // grace is 15 min
    expect((await svc.tick()).overdue).toBe(0);
    await Journey.updateOne({}, { expectedArrival: new Date(Date.now() - 30 * 60000) });
    expect((await post(u.token, `/${s.body.journey.id}/check-in`)).status).toBe(200);
    expect((await svc.tick()).overdue).toBe(0);
    expect((await Journey.findById(s.body.journey.id)).status).toBe('active');
  });

  test('checking in after contacts were told restores the journey and tells them you are safe', async () => {
    const u = await makeUser('A'); const c = await contact(u.user);
    const id = await overdue(u, c);
    await svc.tick();
    const r = await post(u.token, `/${id}/check-in`);
    expect(r.status).toBe(200);
    expect(r.body.journey.status).toBe('active');
    expect(await JourneyNotification.countDocuments({ journeyId: id, notificationType: 'checked_in_safe' })).toBe(1);
  });

  test('extending moves the deadline, clears the overdue state and informs contacts only if they were told', async () => {
    const u = await makeUser('A'); const c = await contact(u.user);
    const id = await overdue(u, c);
    await svc.tick();
    const r = await post(u.token, `/${id}/extend`, { minutes: 30 });
    expect(r.status).toBe(200);
    expect(r.body.journey.status).toBe('active');
    expect(new Date(r.body.journey.expectedArrival).getTime()).toBeGreaterThan(Date.now() + 25 * 60000);
    expect((await Journey.findById(id)).overdueNotifiedAt).toBeNull();
    expect(await JourneyNotification.countDocuments({ journeyId: id, notificationType: 'journey_extended' })).toBe(1);

    const u2 = await makeUser('B'); const c2 = await contact(u2.user);
    const s2 = await startJ(u2.token, { contactIds: [String(c2._id)] });
    await post(u2.token, `/${s2.body.journey.id}/extend`, { minutes: 15 });
    expect(await JourneyNotification.countDocuments({ journeyId: s2.body.journey.id, notificationType: 'journey_extended' })).toBe(0);
  });

  test('extension limits', async () => {
    const u = await makeUser('A');
    const id = (await startJ(u.token, { expectedArrival: new Date(Date.now() + 23 * 3600e3).toISOString() })).body.journey.id;
    expect((await post(u.token, `/${id}/extend`, { minutes: 1 })).status).toBe(400);
    expect((await post(u.token, `/${id}/extend`, { minutes: 9999 })).status).toBe(400);
    expect((await post(u.token, `/${id}/extend`, { minutes: 240 })).status).toBe(400); // beyond 24h in total
  });

  test('journeys left open for 48 hours are closed automatically', async () => {
    const u = await makeUser('A');
    const id = (await startJ(u.token)).body.journey.id;
    await Journey.updateOne({}, { startedAt: new Date(Date.now() - 49 * 3600e3) });
    expect((await svc.tick()).expired).toBe(1);
    const j = await Journey.findById(id);
    expect(j.open).toBe(false);
    expect(j.endReason).toBe('expired');
  });
});

describe('history, detail and authorization', () => {
  test('history is newest first, private to the owner, and hides live position', async () => {
    const a = await makeUser('A'); const eve = await makeUser('Eve');
    const one = await startJ(a.token); await post(a.token, `/${one.body.journey.id}/complete`, { arrived: true });
    const two = await startJ(a.token); await post(a.token, `/${two.body.journey.id}/cancel`);
    const h = await request(app).get(api).set(as(a.token));
    expect(h.body.journeys.map((x) => x.id)).toEqual([two.body.journey.id, one.body.journey.id]);
    expect(h.body.journeys.map((x) => x.status)).toEqual(['cancelled', 'completed']);
    expect(h.body.journeys.every((x) => x.lastLocation === null && x.endedAt)).toBe(true);
    expect((await request(app).get(api).set(as(eve.token))).body.journeys).toHaveLength(0);
  });

  test('detail includes contacts, delivery records and point count; others get 404; /active works', async () => {
    const a = await makeUser('A'); const eve = await makeUser('Eve'); const c = await contact(a.user);
    const s = await startJ(a.token, { contactIds: [String(c._id)] });
    const id = s.body.journey.id;
    const act = await request(app).get(`${api}/active`).set(as(a.token));
    expect(act.body.journey.id).toBe(id);
    expect(act.body.contacts[0].name).toBe('Asha');
    expect(act.body.notifications[0]).toMatchObject({ type: 'journey_started', status: 'sandbox' });
    expect(act.body.pointCount).toBe(1);
    expect((await request(app).get(`${api}/${id}`).set(as(eve.token))).status).toBe(404);
    expect((await request(app).get(`${api}/active`).set(as(eve.token))).body.journey).toBeNull();
    await post(a.token, `/${id}/complete`);
    expect((await request(app).get(`${api}/active`).set(as(a.token))).body.journey).toBeNull();
  });

  test("another user cannot update, check in, extend, revoke, complete or cancel someone else's journey", async () => {
    const a = await makeUser('A'); const eve = await makeUser('Eve');
    const id = (await startJ(a.token)).body.journey.id;
    for (const p of ['/location', '/check-in', '/extend', '/revoke-sharing', '/complete', '/cancel']) {
      expect((await post(eve.token, `/${id}${p}`, { latitude: 1, longitude: 1, minutes: 10 })).status).toBe(404);
    }
    expect((await Journey.findById(id)).open).toBe(true);
    expect((await request(app).post(`${api}/not-an-id/cancel`).set(as(a.token))).status).toBe(400);
    expect((await request(app).post(api).send(body())).status).toBe(401);
  });
});