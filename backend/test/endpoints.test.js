import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { buildApp } from '../src/server.js';

let app;
let pool;
let adminToken;
let staffToken;
let poskoId;
let otherPoskoId;

function createTestPool() {
  const users = [
    { id: '00000000-0000-4000-8000-000000000001', nama: 'Admin Test', username: 'admin-test', role: 'super_admin', posko_id: null, aktif: true },
    { id: '00000000-0000-4000-8000-000000000002', nama: 'Amil Satu', username: 'amil-satu', role: 'amil', posko_id: 1, aktif: true },
    { id: '00000000-0000-4000-8000-000000000003', nama: 'Amil Dua', username: 'amil-dua', role: 'amil', posko_id: 2, aktif: true },
  ];
  const poskos = [
    { id: 1, nomor: 1, nama: 'Posko Satu', wilayah: 'Wilayah Satu', persen_hak_amil: 12.5 },
    { id: 2, nomor: 2, nama: 'Posko Dua', wilayah: 'Wilayah Dua', persen_hak_amil: 12.5 },
  ];

  return {
    async query(sql, params = []) {
      if (sql.includes("SELECT id FROM app_users WHERE role='super_admin'")) return { rows: [{ id: users[0].id }] };
      if (sql.includes('SELECT id,posko_id FROM app_users')) return { rows: users.slice(1).map(({ id, posko_id }) => ({ id, posko_id })) };
      if (sql === 'SELECT id FROM poskos ORDER BY id LIMIT 2') return { rows: poskos.map(({ id }) => ({ id })) };
      if (sql.includes('SELECT id, nama, username, role, posko_id, aktif FROM app_users WHERE id=$1')) {
        return { rows: users.filter(user => user.id === params[0]) };
      }
      if (sql.includes('SELECT id, nomor, nama, wilayah, persen_hak_amil FROM poskos')) return { rows: poskos };
      if (sql.includes("WHERE role='amil' ORDER BY nama")) return { rows: users.slice(1) };
      if (sql.includes('SELECT * FROM app_users WHERE lower(username)=lower($1)')) return { rows: [] };
      if (sql.includes('FROM muzakki WHERE')) {
        return { rows: [{ id: '00000000-0000-4000-8000-000000000010', posko_id: 1, kode_transaksi: '01/TEST', nama: 'Muzakki Test' }] };
      }
      return { rows: [] };
    },
    async end() {},
  };
}

before(async () => {
  process.env.JWT_SECRET ??= 'test-only-secret-with-at-least-thirty-two-bytes';
  process.env.UPLOAD_DIR ??= './.test-uploads';
  const appFixture = await buildApp({
    logger: false,
    pool: createTestPool(),
    jwtSecret: process.env.JWT_SECRET,
    uploadDir: process.env.UPLOAD_DIR,
  });
  app = appFixture.app;
  pool = appFixture.pool;
  const admin = { rows: [{ id: '00000000-0000-4000-8000-000000000001' }] };
  const staff = { rows: [
    { id: '00000000-0000-4000-8000-000000000002', posko_id: 1 },
    { id: '00000000-0000-4000-8000-000000000003', posko_id: 2 },
  ] };
  poskoId = Number(staff.rows[0].posko_id);
  otherPoskoId = Number(staff.rows[1].posko_id);
  adminToken = app.jwt.sign({ sub: admin.rows[0].id });
  staffToken = app.jwt.sign({ sub: staff.rows[0].id });
});

after(async () => {
  if (app) await app.close();
});

test('health endpoint responds without a database', async () => {
  const { app: healthApp } = await buildApp({
    logger: false,
    pool: { query: async () => ({ rows: [] }), end: async () => {} },
    jwtSecret: 'test-only-secret-with-at-least-thirty-two-bytes',
    uploadDir: './.test-uploads',
  });
  const response = await healthApp.inject({ method: 'GET', url: '/health' });
  assert.equal(response.statusCode, 200);
  assert.deepEqual(response.json(), { status: 'ok' });
  await healthApp.close();
});

test('public posko endpoint returns data envelope', async () => {
  const response = await app.inject({ method: 'GET', url: '/api/poskos' });
  assert.equal(response.statusCode, 200);
  assert.ok(Array.isArray(response.json().data));
});

test('login rejects invalid credentials', async () => {
  const response = await app.inject({
    method: 'POST',
    url: '/api/auth/login',
    payload: { username: 'no-such-user-test', password: 'incorrect-password' },
  });
  assert.equal(response.statusCode, 401);
  assert.equal(response.json().error, 'Nama pengguna atau sandi salah');
});

test('protected endpoint rejects missing bearer token', async () => {
  const response = await app.inject({ method: 'GET', url: '/api/auth/me' });
  assert.equal(response.statusCode, 401);
});

test('amil can only query assigned posko', async () => {
  const own = await app.inject({
    method: 'GET', url: `/api/staff/muzakki?posko_id=${poskoId}`,
    headers: { authorization: `Bearer ${staffToken}` },
  });
  assert.equal(own.statusCode, 200);
  const other = await app.inject({
    method: 'GET', url: `/api/staff/muzakki?posko_id=${otherPoskoId}`,
    headers: { authorization: `Bearer ${staffToken}` },
  });
  assert.equal(other.statusCode, 200);
  assert.ok(other.json().data.every(row => Number(row.posko_id) === poskoId));
});

test('amil cannot create muzakki in another posko', async () => {
  const response = await app.inject({
    method: 'POST',
    url: '/api/staff/muzakki',
    headers: { authorization: `Bearer ${staffToken}` },
    payload: {
      posko_id: otherPoskoId, nama: 'Test only', jenis: 'fitrah', zakat_uang: 10,
    },
  });
  assert.equal(response.statusCode, 403);
});

test('admin route forbids amil', async () => {
  const response = await app.inject({
    method: 'GET', url: '/api/admin/profiles',
    headers: { authorization: `Bearer ${staffToken}` },
  });
  assert.equal(response.statusCode, 403);
});

test('admin route permits super_admin', async () => {
  const response = await app.inject({
    method: 'GET', url: '/api/admin/profiles',
    headers: { authorization: `Bearer ${adminToken}` },
  });
  assert.equal(response.statusCode, 200);
  assert.ok(Array.isArray(response.json().data));
});
