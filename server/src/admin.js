import { Router } from 'express';
import crypto from 'node:crypto';
import { db } from './db.js';
import { clean, now, safeEqual } from './util.js';

// المحتوى العام للتطبيق (إعلانات المواسم والإذاعات) — بيتعدّل من لوحة التحكم
export const content = Router();
content.get('/', (req, res) => {
  const t = now();
  const rows = db.prepare('SELECT id,kind,title,body,url,starts_at,ends_at FROM content WHERE active=1 AND (starts_at IS NULL OR starts_at<=?) AND (ends_at IS NULL OR ends_at>=?) ORDER BY id DESC').all(t, t);
  res.set('Cache-Control', 'public, max-age=300').json({ announcements: rows.filter((r) => r.kind === 'announcement'), radios: rows.filter((r) => r.kind === 'radio') });
});

// لوحة التحكم: كلمة سر واحدة من متغيّرات البيئة، وجلسة بتوكن موقّع
export const admin = Router();
const PASS = process.env.ADMIN_PASSWORD || '';
const KEY = process.env.ADMIN_SECRET || crypto.randomBytes(32).toString('hex');
const sign = (exp) => `${exp}.${crypto.createHmac('sha256', KEY).update(String(exp)).digest('base64url')}`;
function authed(req) {
  const [exp, mac] = String(req.headers.authorization || '').replace(/^Bearer /, '').split('.');
  return exp && Number(exp) > now() && safeEqual(sign(exp), `${exp}.${mac}`);
}
const guard = (req, res, next) => (authed(req) ? next() : res.status(401).json({ error: 'سجّل دخول الأول' }));

admin.post('/login', (req, res) => {
  if (!PASS || !safeEqual(req.body?.password, PASS)) return res.status(401).json({ error: 'كلمة السر غلط' });
  res.json({ token: sign(now() + 12 * 3600_000) });
});

admin.get('/stats', guard, (req, res) => {
  const days = db.prepare("SELECT day,key,n FROM stat WHERE day >= date('now','-30 day') ORDER BY day").all();
  const totals = {
    khatmas: db.prepare('SELECT COUNT(*) n FROM khatma').get().n,
    khatmasCompleted: db.prepare('SELECT COALESCE(SUM(rounds_done),0) n FROM khatma').get().n,
    partsDone: db.prepare("SELECT COUNT(*) n FROM khatma_part WHERE status='done'").get().n,
    rooms: db.prepare('SELECT COUNT(*) n FROM room').get().n,
    roomsLive: db.prepare('SELECT COUNT(*) n FROM room WHERE ended_at IS NULL AND created_at > ?').get(now() - 6 * 3600_000).n,
  };
  res.json({ totals, days });
});

admin.get('/content', guard, (req, res) => res.json(db.prepare('SELECT * FROM content ORDER BY id DESC').all()));
admin.post('/content', guard, (req, res) => {
  const b = req.body || {};
  const kind = b.kind === 'radio' ? 'radio' : 'announcement';
  const r = db.prepare('INSERT INTO content(kind,title,body,url,active,starts_at,ends_at,created_at) VALUES(?,?,?,?,?,?,?,?)').run(
    kind, clean(b.title, 120), clean(b.body, 1000), clean(b.url, 300), b.active === false ? 0 : 1, b.starts_at || null, b.ends_at || null, now());
  res.json({ id: r.lastInsertRowid });
});
admin.patch('/content/:id', guard, (req, res) => {
  db.prepare('UPDATE content SET active=? WHERE id=?').run(req.body?.active ? 1 : 0, Number(req.params.id));
  res.json({ ok: true });
});
admin.delete('/content/:id', guard, (req, res) => {
  db.prepare('DELETE FROM content WHERE id=?').run(Number(req.params.id));
  res.json({ ok: true });
});
admin.get('/rooms', guard, (req, res) => res.json(db.prepare('SELECT code,title,host_name,created_at,ended_at FROM room ORDER BY created_at DESC LIMIT 100').all()));
admin.get('/khatmas', guard, (req, res) => res.json(db.prepare(
  "SELECT k.code,k.title,k.round,k.rounds_done,k.updated_at,(SELECT COUNT(*) FROM khatma_part p WHERE p.code=k.code AND p.status='done') done FROM khatma k ORDER BY updated_at DESC LIMIT 100").all()));
