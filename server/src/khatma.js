import { Router } from 'express';
import { db, bump } from './db.js';
import { code, secret, now, clean, safeEqual } from './util.js';

export const khatma = Router();

function load(c, device = '') {
  const k = db.prepare('SELECT code,title,round,rounds_done,created_at,updated_at FROM khatma WHERE code=?').get(c);
  if (!k) return null;
  k.parts = db.prepare('SELECT juz,name,status,at,(device IS NOT NULL AND device=?) AS mine FROM khatma_part WHERE code=? ORDER BY juz').all(device, c)
    .map((p) => ({ ...p, mine: !!p.mine }));
  k.done = k.parts.filter((p) => p.status === 'done').length;
  return k;
}

// إنشاء ختمة جماعية: ٣٠ جزء، كل واحد ياخد جزء أو أكتر
khatma.post('/', (req, res) => {
  const title = clean(req.body?.title) || 'ختمة جماعية';
  let c;
  do c = code(6); while (db.prepare('SELECT 1 FROM khatma WHERE code=?').get(c));
  const adminKey = secret();
  const t = now();
  db.transaction(() => {
    db.prepare('INSERT INTO khatma(code,title,admin_key,created_at,updated_at) VALUES(?,?,?,?,?)').run(c, title, adminKey, t, t);
    const ins = db.prepare('INSERT INTO khatma_part(code,juz) VALUES(?,?)');
    for (let j = 1; j <= 30; j++) ins.run(c, j);
  })();
  bump('khatma_created');
  res.json({ ...load(c), adminKey });
});

khatma.get('/:code', (req, res) => {
  const k = load(clean(req.params.code, 12).toUpperCase(), clean(req.query.device, 64));
  if (!k) return res.status(404).json({ error: 'الكود ده مش موجود' });
  res.json(k);
});

// حجز جزء
khatma.post('/:code/claim', (req, res) => {
  const c = clean(req.params.code, 12).toUpperCase();
  const juz = Number(req.body?.juz), name = clean(req.body?.name, 40), device = clean(req.body?.device, 64);
  if (!(juz >= 1 && juz <= 30) || !name || !device) return res.status(400).json({ error: 'بيانات ناقصة' });
  const r = db.prepare("UPDATE khatma_part SET name=?,device=?,status='taken',at=? WHERE code=? AND juz=? AND status='free'").run(name, device, now(), c, juz);
  if (!r.changes) return res.status(409).json({ error: 'الجزء ده اتحجز قبلك' });
  db.prepare('UPDATE khatma SET updated_at=? WHERE code=?').run(now(), c);
  bump('khatma_claim');
  res.json(load(c, device));
});

// خلّصت الجزء — ولو الـ٣٠ خلصوا تبدأ ختمة جديدة تلقائي
khatma.post('/:code/done', (req, res) => {
  const c = clean(req.params.code, 12).toUpperCase();
  const juz = Number(req.body?.juz), device = clean(req.body?.device, 64);
  const r = db.prepare("UPDATE khatma_part SET status='done',at=? WHERE code=? AND juz=? AND device=? AND status='taken'").run(now(), c, juz, device);
  if (!r.changes) return res.status(409).json({ error: 'الجزء ده مش محجوز باسمك' });
  let k = load(c, device);
  let completed = false;
  if (k.done === 30) {
    completed = true;
    db.transaction(() => {
      db.prepare('UPDATE khatma SET round=round+1, rounds_done=rounds_done+1, updated_at=? WHERE code=?').run(now(), c);
      db.prepare("UPDATE khatma_part SET status='free',name=NULL,device=NULL,at=NULL WHERE code=?").run(c);
    })();
    bump('khatma_completed');
    k = load(c, device);
  }
  res.json({ ...k, completed });
});

// إلغاء الحجز (صاحب الجزء أو مدير الختمة)
khatma.post('/:code/release', (req, res) => {
  const c = clean(req.params.code, 12).toUpperCase();
  const juz = Number(req.body?.juz), device = clean(req.body?.device, 64), adminKey = req.body?.adminKey;
  const k = db.prepare('SELECT admin_key FROM khatma WHERE code=?').get(c);
  if (!k) return res.status(404).json({ error: 'الكود ده مش موجود' });
  const isAdmin = adminKey && safeEqual(adminKey, k.admin_key);
  const r = isAdmin
    ? db.prepare("UPDATE khatma_part SET status='free',name=NULL,device=NULL,at=NULL WHERE code=? AND juz=?").run(c, juz)
    : db.prepare("UPDATE khatma_part SET status='free',name=NULL,device=NULL,at=NULL WHERE code=? AND juz=? AND device=? AND status='taken'").run(c, juz, device);
  if (!r.changes) return res.status(409).json({ error: 'مينفعش تلغي الجزء ده' });
  res.json(load(c, device));
});
