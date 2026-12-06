import express from 'express';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { khatma } from './khatma.js';
import { rooms } from './rooms.js';
import { admin, content } from './admin.js';
import { rateLimit } from './util.js';

const app = express();
app.disable('x-powered-by');
app.set('trust proxy', true);
app.use(express.json({ limit: '32kb' }));
app.use((req, res, next) => {
  res.set('X-Content-Type-Options', 'nosniff');
  next();
});

app.get('/health', (req, res) => res.json({ ok: true, service: 'murattil', time: new Date().toISOString() }));
app.use('/api', rateLimit({ max: 120 }));
app.use('/api/khatma', khatma);
app.use('/api/rooms', rooms);
app.use('/api/content', content);
app.use('/api/admin', rateLimit({ max: 30 }), admin);
app.use('/admin', express.static(path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'admin')));
// رابط مشاركة: يفتح التطبيق أو صفحة التحميل
app.get(['/k/:code', '/r/:code'], (req, res) => {
  const kind = req.path.startsWith('/k/') ? 'الختمة الجماعية' : 'جلسة التسميع';
  res.type('html').send(`<!doctype html><html lang="ar" dir="rtl"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>مُرتِّل — ${kind}</title><body style="font-family:system-ui;text-align:center;padding:40px;background:#f7f2e7;color:#162438">
<h2>${kind}</h2><p>افتح تطبيق «مُرتِّل» واكتب الكود:</p><p style="font-size:34px;letter-spacing:6px;font-weight:800">${String(req.params.code).replace(/[^A-Z0-9]/gi, '').slice(0, 8)}</p>
<p><a href="https://play.google.com/store/apps/details?id=com.murattil.quran">حمّل مُرتِّل من Google Play</a></p></body></html>`);
});
app.use((err, req, res, next) => {
  console.error(err);
  res.status(500).json({ error: 'حصل خطأ في السيرفر' });
});

const port = Number(process.env.PORT || 8080);
app.listen(port, () => console.log(`murattil server on :${port}`));
