import Database from 'better-sqlite3';
import fs from 'node:fs';
import path from 'node:path';

const file = process.env.DB_FILE || '/data/murattil.db';
fs.mkdirSync(path.dirname(file), { recursive: true });
export const db = new Database(file);
db.pragma('journal_mode = WAL');
db.pragma('foreign_keys = ON');

db.exec(`
CREATE TABLE IF NOT EXISTS khatma (
  code TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  admin_key TEXT NOT NULL,
  round INTEGER NOT NULL DEFAULT 1,
  rounds_done INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS khatma_part (
  code TEXT NOT NULL REFERENCES khatma(code) ON DELETE CASCADE,
  juz INTEGER NOT NULL,
  name TEXT,
  device TEXT,
  status TEXT NOT NULL DEFAULT 'free',   -- free | taken | done
  at INTEGER,
  PRIMARY KEY (code, juz)
);
CREATE TABLE IF NOT EXISTS room (
  code TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  host_name TEXT NOT NULL,
  host_key TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  ended_at INTEGER
);
CREATE TABLE IF NOT EXISTS content (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  kind TEXT NOT NULL,            -- announcement | radio
  title TEXT NOT NULL,
  body TEXT,
  url TEXT,
  active INTEGER NOT NULL DEFAULT 1,
  starts_at INTEGER,
  ends_at INTEGER,
  created_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS stat (
  day TEXT NOT NULL,
  key TEXT NOT NULL,
  n INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (day, key)
);
`);

/** عدّاد مجمّع بالأيام (من غير أي بيانات عن الأشخاص) */
export function bump(key) {
  const day = new Date().toISOString().slice(0, 10);
  db.prepare('INSERT INTO stat(day,key,n) VALUES(?,?,1) ON CONFLICT(day,key) DO UPDATE SET n=n+1').run(day, key);
}
