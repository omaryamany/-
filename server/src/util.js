import crypto from 'node:crypto';

// أكواد سهلة تتقري وتتكتب (من غير حروف ملخبطة زي O/0 و I/1)
const ALPHA = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
export function code(n = 6) {
  const b = crypto.randomBytes(n);
  return Array.from(b, (x) => ALPHA[x % ALPHA.length]).join('');
}
export const secret = () => crypto.randomBytes(18).toString('base64url');
export const now = () => Date.now();

export function clean(s, max = 60) {
  return String(s ?? '').replace(/[\u0000-\u001f<>]/g, '').trim().slice(0, max);
}

export function safeEqual(a, b) {
  const x = Buffer.from(String(a ?? '')), y = Buffer.from(String(b ?? ''));
  return x.length === y.length && crypto.timingSafeEqual(x, y);
}

/** حد بسيط للطلبات لكل IP (في الذاكرة) */
export function rateLimit({ windowMs = 60_000, max = 60 } = {}) {
  const hits = new Map();
  setInterval(() => hits.clear(), windowMs).unref();
  return (req, res, next) => {
    const ip = req.headers['x-forwarded-for']?.toString().split(',')[0].trim() || req.socket.remoteAddress;
    const n = (hits.get(ip) || 0) + 1;
    hits.set(ip, n);
    if (n > max) return res.status(429).json({ error: 'طلبات كتير، استنى دقيقة وجرّب تاني' });
    next();
  };
}
