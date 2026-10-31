process.env.NODE_ENV = 'test';
const express = require('express');
const request = require('supertest');
const mongoose = require('mongoose');
const jwt = require('jsonwebtoken');
const { MongoMemoryServer } = require('mongodb-memory-server');
const { JWT_SECRET, MAX_MEMBERS } = require('../src/config/env');
const User = require('../src/models/User');
const Family = require('../src/models/Family');
const Invitation = require('../src/models/Invitation');
const familyRoutes = require('../src/routes/family.routes');

jest.setTimeout(120000);

let mongod;
let app;
let seq = 0;

beforeAll(async () => {
  mongod = await MongoMemoryServer.create();
  await mongoose.connect(mongod.getUri());
  await Invitation.init();
  app = express();
  app.use(express.json());
  app.use('/api/families', familyRoutes);
  // eslint-disable-next-line no-unused-vars
  app.use((err, req, res, next) => res.status(500).json({ error: err.message }));
});

afterAll(async () => {
  await mongoose.disconnect();
  if (mongod) await mongod.stop();
});

beforeEach(async () => {
  await Promise.all([User.deleteMany({}), Family.deleteMany({}), Invitation.deleteMany({})]);
});

async function makeUser(name) {
  seq += 1;
  const user = await User.create({ name, email: `u${seq}@test.io`, passwordHash: 'x', phoneNumber: '+911234567890' });
  const token = jwt.sign({ sub: String(user._id) }, JWT_SECRET, { expiresIn: '1h' });
  return { user, token };
}
const as = (t) => ({ Authorization: `Bearer ${t}` });
const createFamily = (token, name = 'The Smiths') =>
  request(app).post('/api/families').set(as(token)).send({ name });
const join = (token, code) => request(app).post('/api/families/join').set(as(token)).send({ code });

describe('family creation', () => {
  test('creates a family, makes the caller owner, returns a code once, stores only a hash', async () => {
    const { token } = await makeUser('Owner');
    const r = await createFamily(token);
    expect(r.status).toBe(201);
    expect(r.body.role).toBe('owner');
    expect(r.body.invitationCode).toMatch(/^[A-Z0-9]{10}$/);
    const stored = await Invitation.findOne();
    expect(stored.codeHash).not.toContain(r.body.invitationCode);
    expect(stored.codeHash).toHaveLength(64);
  });

  test('rejects a bad name', async () => {
    const { token } = await makeUser('Owner');
    expect((await createFamily(token, ' ')).status).toBe(400);
    expect((await createFamily(token, 'x'.repeat(61))).status).toBe(400);
  });

  test('a user already in a family cannot create another', async () => {
    const { token } = await makeUser('Owner');
    await createFamily(token);
    expect((await createFamily(token, 'Second')).status).toBe(409);
  });
});

describe('joining', () => {
  test('valid code adds the member; /mine shows both', async () => {
    const a = await makeUser('Alice');
    const b = await makeUser('Bob');
    const { body } = await createFamily(a.token);
    const r = await join(b.token, body.invitationCode);
    expect(r.status).toBe(200);
    const mine = await request(app).get('/api/families/mine').set(as(b.token));
    expect(mine.body.members).toHaveLength(2);
    expect(mine.body.role).toBe('member');
    expect(mine.body.invitations).toEqual([]); // members never see invitations
  });

  test('accepts lowercase and dashes', async () => {
    const a = await makeUser('Alice');
    const b = await makeUser('Bob');
    const { body } = await createFamily(a.token);
    const c = body.invitationCode.toLowerCase();
    expect((await join(b.token, `${c.slice(0, 5)}-${c.slice(5)}`)).status).toBe(200);
  });

  test('invalid code', async () => {
    const b = await makeUser('Bob');
    expect((await join(b.token, 'ZZZZZZZZZZ')).status).toBe(404);
    expect((await join(b.token, '')).status).toBe(400);
  });

  test('expired code', async () => {
    const a = await makeUser('Alice');
    const b = await makeUser('Bob');
    const { body } = await createFamily(a.token);
    await Invitation.updateOne({}, { expiresAt: new Date(Date.now() - 1000) });
    const r = await join(b.token, body.invitationCode);
    expect(r.status).toBe(410);
    expect(r.body.error).toMatch(/expired/i);
  });

  test('revoked code', async () => {
    const a = await makeUser('Alice');
    const b = await makeUser('Bob');
    const { body } = await createFamily(a.token);
    const rev = await request(app)
      .post(`/api/families/${body.family.id}/invitations/${body.invitation.id}/revoke`)
      .set(as(a.token));
    expect(rev.status).toBe(200);
    expect((await join(b.token, body.invitationCode)).status).toBe(410);
  });

  test('usage limit', async () => {
    const a = await makeUser('Alice');
    const b = await makeUser('Bob');
    const c = await makeUser('Cara');
    const created = await createFamily(a.token);
    const inv = await request(app)
      .post(`/api/families/${created.body.family.id}/invitations`)
      .set(as(a.token)).send({ maxUses: 1, expiresInHours: 1 });
    expect((await join(b.token, inv.body.invitationCode)).status).toBe(200);
    const second = await join(c.token, inv.body.invitationCode);
    expect(second.status).toBe(410);
    expect(second.body.error).toMatch(/limit/i);
  });

  test('duplicate membership is rejected and does not consume the code', async () => {
    const a = await makeUser('Alice');
    const b = await makeUser('Bob');
    const { body } = await createFamily(a.token);
    await join(b.token, body.invitationCode);
    const again = await join(b.token, body.invitationCode);
    expect(again.status).toBe(409);
    expect((await join(a.token, body.invitationCode)).status).toBe(409);
    expect((await Invitation.findOne()).usedCount).toBe(1);
    expect((await Family.findOne()).memberIds).toHaveLength(2);
  });

  test('full family', async () => {
    const a = await makeUser('Alice');
    const b = await makeUser('Bob');
    const { body } = await createFamily(a.token);
    const max = Number(MAX_MEMBERS) || 10;
    const fillers = Array.from({ length: max - 1 }, () => new mongoose.Types.ObjectId());
    await Family.updateOne({}, { $push: { memberIds: { $each: fillers } } });
    expect((await join(b.token, body.invitationCode)).status).toBe(409);
  });

  test('no token is rejected', async () => {
    expect((await request(app).post('/api/families/join').send({ code: 'ABC' })).status).toBe(401);
  });
});

describe('members, privacy and permissions', () => {
  async function familyOfTwo() {
    const a = await makeUser('Alice');
    const b = await makeUser('Bob');
    const created = await createFamily(a.token);
    await join(b.token, created.body.invitationCode);
    return { a, b, familyId: created.body.family.id };
  }

  test('member list has roles and consent, and no email or phone', async () => {
    const { a, familyId } = await familyOfTwo();
    const r = await request(app).get(`/api/families/${familyId}/members`).set(as(a.token));
    expect(r.status).toBe(200);
    expect(r.body.members.map((m) => m.role)).toEqual(['owner', 'member']);
    const text = JSON.stringify(r.body);
    expect(text).not.toMatch(/email|phoneNumber|@test\.io|\+91/);
    expect(r.body.members[0].shareLocation).toBe(false);
  });

  test('a non-member cannot read the family or its members', async () => {
    const { familyId } = await familyOfTwo();
    const stranger = await makeUser('Eve');
    expect((await request(app).get(`/api/families/${familyId}`).set(as(stranger.token))).status).toBe(403);
    expect((await request(app).get(`/api/families/${familyId}/members`).set(as(stranger.token))).status).toBe(403);
    expect((await request(app).get(`/api/families/${familyId}/members`)).status).toBe(401);
  });

  test('a plain member cannot manage invitations', async () => {
    const { b, familyId } = await familyOfTwo();
    expect((await request(app).post(`/api/families/${familyId}/invitations`).set(as(b.token)).send({})).status).toBe(403);
    expect((await request(app).get(`/api/families/${familyId}/invitations`).set(as(b.token))).status).toBe(403);
  });

  test('nobody can promote themselves', async () => {
    const { b, familyId } = await familyOfTwo();
    const r = await request(app)
      .post(`/api/families/${familyId}/members/${b.user._id}/role`)
      .set(as(b.token)).send({ role: 'admin' });
    expect(r.status).toBe(403);
    expect((await Family.findById(familyId)).adminIds).toHaveLength(0);
  });

  test('owner can promote and remove; owner cannot be removed', async () => {
    const { a, b, familyId } = await familyOfTwo();
    const up = await request(app).post(`/api/families/${familyId}/members/${b.user._id}/role`).set(as(a.token)).send({ role: 'admin' });
    expect(up.status).toBe(200);
    const rmOwner = await request(app).post(`/api/families/${familyId}/members/${a.user._id}/remove`).set(as(b.token));
    expect(rmOwner.status).toBe(400);
    const rm = await request(app).post(`/api/families/${familyId}/members/${b.user._id}/remove`).set(as(a.token));
    expect(rm.status).toBe(200);
    expect((await Family.findById(familyId)).memberIds).toHaveLength(1);
  });

  test('a member can only change their own consent flag', async () => {
    const { b, familyId } = await familyOfTwo();
    const r = await request(app).post(`/api/families/${familyId}/consent`).set(as(b.token)).send({ shareLocation: true });
    expect(r.status).toBe(200);
    const list = await request(app).get(`/api/families/${familyId}/members`).set(as(b.token));
    expect(list.body.members.find((m) => m.isMe).shareLocation).toBe(true);
    expect((await request(app).post(`/api/families/${familyId}/consent`).set(as(b.token)).send({ shareLocation: 'yes' })).status).toBe(400);
  });

  test('owner must transfer ownership before leaving', async () => {
    const { a, b, familyId } = await familyOfTwo();
    expect((await request(app).post(`/api/families/${familyId}/leave`).set(as(a.token))).status).toBe(400);
    expect((await request(app).post(`/api/families/${familyId}/manager`).set(as(a.token)).send({ newManagerId: String(b.user._id) })).status).toBe(200);
    expect((await request(app).post(`/api/families/${familyId}/leave`).set(as(a.token))).status).toBe(200);
  });
});