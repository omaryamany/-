// خطوط صفحات مصحف المدينة (مجمع الملك فهد — QCF V1): خط لكل صفحة (٦٠٤ ملف، حوالي ٥٠ ميجا).
// جوه التطبيق بيتحط أول ٣ صفحات بس (assets/qcf/)؛ الباقي التطبيق بينزّله مرة واحدة ويحفظه.
// LIMIT=604 لتنزيل الكل (بيستخدمه فرع qcf الاحتياطي).
// الملفات مش بتترفع على git — شغّل السكريبت مرة واحدة قبل أول بناء:
//   node tool/fetch_mushaf_fonts.mjs
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const BASE = "https://static.qurancdn.com/fonts/quran/hafs/v1/ttf";
const dir = path.join(path.dirname(fileURLToPath(import.meta.url)), "..", "assets", "qcf");
fs.mkdirSync(dir, { recursive: true });

let got = 0;
const LIMIT = Number(process.env.LIMIT || 3);
const dirOut = process.env.OUT ? path.resolve(process.env.OUT) : dir;
fs.mkdirSync(dirOut, { recursive: true });
for (const f of fs.readdirSync(dirOut)) {
  const m = f.match(/^p(\d+)\.ttf$/);
  if (m && Number(m[1]) > LIMIT) fs.rmSync(path.join(dirOut, f));
}
for (let p = 1; p <= LIMIT; p++) {
  const file = path.join(dirOut, `p${p}.ttf`);
  if (fs.existsSync(file) && fs.statSync(file).size > 1000) continue;
  for (let i = 0; i < 4; i++) {
    try {
      const r = await fetch(`${BASE}/p${p}.ttf`);
      if (!r.ok) throw new Error(String(r.status));
      fs.writeFileSync(file, Buffer.from(await r.arrayBuffer()));
      got++;
      break;
    } catch (e) {
      if (i === 3) throw new Error(`p${p}.ttf: ${e}`);
      await new Promise((res) => setTimeout(res, 1000 * (i + 1)));
    }
  }
  if (p % 50 === 0) console.log(`${p}/604`);
}

const files = fs.readdirSync(dirOut).filter((f) => f.endsWith(".ttf"));
if (files.length !== LIMIT) throw new Error(`expected ${LIMIT} fonts, found ${files.length}`);
const size = files.reduce((s, f) => s + fs.statSync(path.join(dirOut, f)).size, 0);
console.log(`تمام ✅ +${got} ملف — الإجمالي ${(size / 1024 / 1024).toFixed(1)} ميجا في ${dir}`);
