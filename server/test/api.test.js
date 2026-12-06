import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const PORT = 18090;
const base = `http://127.0.0.1:${PORT}`;
let srv;
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'murattil-'));
const post = (p, b) => fetch(base + p, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(b) }).then(async (r) => ({ s: r.status, j: await r.json() }));

before(async () => {
  srv = spawn(process.execPath, ['src/index.js'], {
    env: { ...process.env, PORT, DB_FILE: path.join(dir, 't.db'), ADMIN_PASSWORD: 'pw', LIVEKIT_URL: 'wss://lk.test', LIVEKIT_API_KEY: 'k', LIVEKIT_API_SECRET: 's'.repeat(32) },
    stdio: 'inherit',
  });
  for (let i = 0; i < 50; i++) {
    try { if ((await fetch(base + '/health')).ok) return; } catch {}
    await new Promise((r) => setTimeout(r, 100));
  }
  throw new Error('server did not start');
});
after(() => srv.kill());

test('group khatma: create, claim, conflict, done, complete round', async () => {
  const { j: k } = await post('/api/khatma', { title: 'ختمة العيلة' });
  assert.equal(k.code.length, 6);
  assert.equal(k.parts.length, 30);
  assert.ok(k.adminKey);
  const c1 = await post(`/api/khatma/${k.code}/claim`, { juz: 1, name: 'عمر', device: 'd1' });
  assert.equal(c1.s, 200);
  assert.equal(c1.j.parts[0].mine, true);
  const other = await (await fetch(`${base}/api/khatma/${k.code}?device=d2`)).json();
  assert.equal(other.parts[0].mine, false);
  assert.equal(other.parts[0].device, undefined);
  const c2 = await post(`/api/khatma/${k.code}/claim`, { juz: 1, name: 'علي', device: 'd2' });
  assert.equal(c2.s, 409);
  const bad = await post(`/api/khatma/${k.code}/done`, { juz: 1, device: 'd2' });
  assert.equal(bad.s, 409);
  for (let j = 2; j <= 30; j++) await post(`/api/khatma/${k.code}/claim`, { juz: j, name: 'x', device: 'd1' });
  let last;
  for (let j = 1; j <= 30; j++) last = await post(`/api/khatma/${k.code}/done`, { juz: j, device: 'd1' });
  assert.equal(last.j.completed, true);
  assert.equal(last.j.round, 2);
  assert.equal(last.j.rounds_done, 1);
  assert.ok(last.j.parts.every((p) => p.status === 'free'));
  assert.equal((await fetch(base + '/api/khatma/NOPE00')).status, 404);
});

test('rooms: host token can publish, listener cannot', async () => {
  const { j: r } = await post('/api/rooms', { title: 'حلقة الفجر', host: 'الشيخ' });
  const h = await post(`/api/rooms/${r.code}/token`, { name: 'الشيخ', device: 'h1', hostKey: r.hostKey });
  const l = await post(`/api/rooms/${r.code}/token`, { name: 'طالب', device: 's1' });
  const claims = (t) => JSON.parse(Buffer.from(t.split('.')[1], 'base64url').toString());
  assert.equal(h.j.host, true);
  assert.equal(claims(h.j.token).video.canPublish, true);
  assert.equal(l.j.host, false);
  assert.equal(claims(l.j.token).video.canPublish, false);
  assert.equal((await post(`/api/rooms/${r.code}/floor`, { hostKey: 'wrong', identity: 'u-s1', allow: true })).s, 403);
});

test('admin: login, content shows in public feed', async () => {
  assert.equal((await post('/api/admin/login', { password: 'nope' })).s, 401);
  const { j } = await post('/api/admin/login', { password: 'pw' });
  const auth = { 'Content-Type': 'application/json', Authorization: 'Bearer ' + j.token };
  await fetch(base + '/api/admin/content', { method: 'POST', headers: auth, body: JSON.stringify({ kind: 'announcement', title: 'رمضان كريم', body: 'كل سنة وانتم طيبين' }) });
  const feed = await (await fetch(base + '/api/content')).json();
  assert.equal(feed.announcements[0].title, 'رمضان كريم');
  const st = await (await fetch(base + '/api/admin/stats', { headers: auth })).json();
  assert.ok(st.totals.khatmas >= 1);
  assert.equal((await fetch(base + '/api/admin/stats')).status, 401);
});
