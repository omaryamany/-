"""يبني assets/quran/meanings.json من بيانات «الموسوعة القرآنية» (quranpedia.net، نسخة 2026-11-28).
الكتب المستخدمة كتب غريب تراثية (ملك عام): تذكرة الأريب لابن الجوزي، والتبيان لابن الهائم.
الاستخدام: python3 tool/data/build_meanings.py meanings.json  (الملف من فرع data)"""
import json, re, sys

BOOKS = {208: 0, 327: 1}  # 0 = ابن الجوزي، 1 = ابن الهائم

def clean(s):
    s = re.sub(r'\[زه\]', '', s)
    s = re.sub(r'\s+([.،؛:])', r'\1', s)
    s = re.sub(r'\s{2,}', ' ', s)
    s = s.replace('- تعالى-', '-تعالى-').strip()
    return s

d = json.load(open(sys.argv[1]))
out = {}
for a in d['data']:
    key = f"{a['surah']}:{a['ayah']}"
    for m in a['meanings']:
        b = BOOKS.get(m['book_info']['id'])
        if b is None:
            continue
        for w in m['words']:
            t, mean = clean(w['text']), clean(w['meaning'])
            if t and mean:
                out.setdefault(key, []).append([t, mean, b])
# ترتيب: كلمات ابن الهائم (أشمل) ثم ابن الجوزي، من غير تكرار نفس الشرح
for k, v in out.items():
    seen, res = set(), []
    for t, mean, b in sorted(v, key=lambda x: -x[2]):
        if (t, mean) in seen:
            continue
        seen.add((t, mean)); res.append([t, mean, b])
    out[k] = res
json.dump({'v': d['license']['version'], 'src': 'quranpedia.net', 'books': ['تذكرة الأريب في تفسير الغريب — ابن الجوزي', 'التبيان في تفسير غريب القرآن — ابن الهائم'], 'a': out},
          open('assets/quran/meanings.json', 'w'), ensure_ascii=False, separators=(',', ':'))
print('ayat', len(out), 'words', sum(len(v) for v in out.values()))
