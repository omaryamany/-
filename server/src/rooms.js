import { Router } from 'express';
import { AccessToken, RoomServiceClient, TrackSource } from 'livekit-server-sdk';
import { db, bump } from './db.js';
import { code, secret, now, clean, safeEqual } from './util.js';

// جلسات تسميع صوتية: الشيخ (المضيف) بيفتح جلسة بكود، والطلاب يدخلوا يسمعوا،
// والشيخ بيدّي الكلمة لطالب واحد يقرأ (صوت فقط — من غير كاميرا).
export const rooms = Router();

const LK_URL = process.env.LIVEKIT_URL;            // wss://… للتطبيق
const LK_API = process.env.LIVEKIT_API_URL || LK_URL?.replace(/^wss?:/, 'http:');
const KEY = process.env.LIVEKIT_API_KEY, SECRET = process.env.LIVEKIT_API_SECRET;
const svc = () => new RoomServiceClient(LK_API, KEY, SECRET);

function room(c) {
  return db.prepare('SELECT code,title,host_name,host_key,created_at,ended_at FROM room WHERE code=?').get(c);
}

rooms.post('/', (req, res) => {
  const title = clean(req.body?.title) || 'جلسة تسميع';
  const host = clean(req.body?.host, 40) || 'المُقرئ';
  let c;
  do c = code(6); while (room(c));
  const hostKey = secret();
  db.prepare('INSERT INTO room(code,title,host_name,host_key,created_at) VALUES(?,?,?,?,?)').run(c, title, host, hostKey, now());
  bump('room_created');
  res.json({ code: c, title, host, hostKey });
});

rooms.get('/:code', async (req, res) => {
  const r = room(clean(req.params.code, 12).toUpperCase());
  if (!r || r.ended_at) return res.status(404).json({ error: 'الجلسة دي مش موجودة أو خلصت' });
  let count = 0;
  try { count = (await svc().listParticipants(r.code)).length; } catch {}
  res.json({ code: r.code, title: r.title, host: r.host_name, listeners: count });
});

// توكن الدخول: المضيف يقدر يتكلم، والباقي يسمع بس لحد ما المضيف يدّيله الكلمة
rooms.post('/:code/token', async (req, res) => {
  const r = room(clean(req.params.code, 12).toUpperCase());
  if (!r || r.ended_at) return res.status(404).json({ error: 'الجلسة دي مش موجودة أو خلصت' });
  const name = clean(req.body?.name, 40) || 'مستمع';
  const device = clean(req.body?.device, 64) || secret();
  const isHost = !!req.body?.hostKey && safeEqual(req.body.hostKey, r.host_key);
  const at = new AccessToken(KEY, SECRET, { identity: `${isHost ? 'host' : 'u'}-${device}`, name, ttl: '6h', metadata: JSON.stringify({ host: isHost }) });
  at.addGrant({
    room: r.code,
    roomJoin: true,
    canSubscribe: true,
    canPublish: isHost,
    canPublishData: true,
    canPublishSources: [TrackSource.MICROPHONE],
    roomAdmin: isHost,
  });
  bump(isHost ? 'room_host_join' : 'room_join');
  res.json({ url: LK_URL, token: await at.toJwt(), host: isHost, title: r.title });
});

// المضيف يدّي/يسحب الكلمة من مشارك
rooms.post('/:code/floor', async (req, res) => {
  const r = room(clean(req.params.code, 12).toUpperCase());
  if (!r || !safeEqual(req.body?.hostKey, r.host_key)) return res.status(403).json({ error: 'غير مسموح' });
  const identity = clean(req.body?.identity, 100), allow = !!req.body?.allow;
  try {
    await svc().updateParticipant(r.code, identity, undefined, {
      canSubscribe: true, canPublish: allow, canPublishData: true, canPublishSources: [TrackSource.MICROPHONE],
    });
    res.json({ ok: true });
  } catch (e) {
    res.status(500).json({ error: 'تعذّر تغيير الصلاحية' });
  }
});

rooms.post('/:code/end', async (req, res) => {
  const r = room(clean(req.params.code, 12).toUpperCase());
  if (!r || !safeEqual(req.body?.hostKey, r.host_key)) return res.status(403).json({ error: 'غير مسموح' });
  db.prepare('UPDATE room SET ended_at=? WHERE code=?').run(now(), r.code);
  try { await svc().deleteRoom(r.code); } catch {}
  res.json({ ok: true });
});
