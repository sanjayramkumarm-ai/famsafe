process.env.NODE_ENV = 'test';
const express = require('express');
const request = require('supertest');
const mongoose = require('mongoose');
const jwt = require('jsonwebtoken');
const { MongoMemoryServer } = require('mongodb-memory-server');
const { JWT_SECRET } = require('../src/config/env');
const User = require('../src/models/User');
const ProfilePhoto = require('../src/models/ProfilePhoto');

jest.setTimeout(120000);
let mongod; let app; let seq = 0;

beforeAll(async () => {
  mongod = await MongoMemoryServer.create();
  await mongoose.connect(mongod.getUri());
  app = express();
  app.use(express.json());
  app.use('/api/account/photo', require('../src/routes/photo.routes'));
  // eslint-disable-next-line no-unused-vars
  app.use((err, req, res, next) => res.status(err.status || 500).json({ error: err.message }));
});
afterAll(async () => { await mongoose.disconnect(); if (mongod) await mongod.stop(); });
beforeEach(async () => { await Promise.all([User.deleteMany({}), ProfilePhoto.deleteMany({})]); });

async function makeUser(name) {
  seq += 1;
  const user = await User.create({ name, email: `p${seq}@test.io`, passwordHash: 'x', phoneNumber: '' });
  return { user, token: jwt.sign({ sub: String(user._id) }, JWT_SECRET, { expiresIn: '1h' }) };
}
const as = (t) => ({ Authorization: `Bearer ${t}` });
const png = Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), Buffer.alloc(40, 7)]);
const put = (t, buf, type = 'image/png') => request(app).put('/api/account/photo').set(as(t)).set('Content-Type', type).send(buf);

test('upload, read back, replace and delete', async () => {
  const a = await makeUser('A');
  expect((await request(app).get('/api/account/photo').set(as(a.token))).status).toBe(404);
  expect((await put(a.token, png)).status).toBe(200);
  const g = await request(app).get('/api/account/photo').set(as(a.token)).buffer(true).parse((res, cb) => {
    const d = []; res.on('data', (c) => d.push(c)); res.on('end', () => cb(null, Buffer.concat(d)));
  });
  expect(g.status).toBe(200);
  expect(g.headers['content-type']).toMatch(/image\/png/);
  expect(g.body.equals(png)).toBe(true);
  expect((await put(a.token, png)).status).toBe(200);
  expect(await ProfilePhoto.countDocuments()).toBe(1);
  expect((await request(app).delete('/api/account/photo').set(as(a.token))).status).toBe(200);
  expect((await request(app).get('/api/account/photo').set(as(a.token))).status).toBe(404);
});

test('rejects non-images, empty bodies and oversized files', async () => {
  const a = await makeUser('A');
  expect((await put(a.token, Buffer.from('<script>alert(1)</script>'), 'image/png')).status).toBe(400);
  expect((await put(a.token, Buffer.alloc(0))).status).toBe(400);
  const big = Buffer.concat([png, Buffer.alloc(3 * 1024 * 1024)]);
  expect((await put(a.token, big)).status).toBe(413);
  expect(await ProfilePhoto.countDocuments()).toBe(0);
});

test('photos are private to their owner and need a token', async () => {
  const a = await makeUser('A'); const eve = await makeUser('Eve');
  await put(a.token, png);
  expect((await request(app).get('/api/account/photo').set(as(eve.token))).status).toBe(404);
  expect((await request(app).get('/api/account/photo')).status).toBe(401);
  expect((await put('bad.token', png)).status).toBe(401);
});