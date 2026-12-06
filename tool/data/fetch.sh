#!/bin/bash
# بيجيب بيانات خارجية (من مصادر مفتوحة) ويحطها في فرع data عشان نفحصها ونحوّلها.
# v1: غريب القرآن (معاني الكلمات) من الموسوعة القرآنية quranpedia.net
set -e
mkdir -p out
curl -fsSL -A "murattil-ci" -o out/meanings.json.gz https://quranpedia.net/dumps/meanings.json.gz
curl -fsSL -A "murattil-ci" -o out/LICENSE.md https://quranpedia.net/dumps/LICENSE.md || true
gunzip -kf out/meanings.json.gz
# v2: فهرس المصاحف + مصحف التجويد الملوّن + ورش (للمرحلة ٤)
for f in mushafs-index mushafs-11 mushafs-4; do
  curl -fsSL -A "murattil-ci" -o out/$f.json.gz https://quranpedia.net/dumps/$f.json.gz && gunzip -kf out/$f.json.gz && head -c 4000 out/$f.json > out/$f.sample.json || echo "fail $f"
done
python3 - <<'PY'
import json
d=json.load(open('out/meanings.json'))
def show(x,depth=0):
    if isinstance(x,dict):
        print(' '*depth+'dict keys:',list(x.keys())[:15])
        for k in list(x.keys())[:3]: print(' '*depth+'-',k); show(x[k],depth+2)
    elif isinstance(x,list):
        print(' '*depth+'list len',len(x))
        if x: show(x[0],depth+2)
    else: print(' '*depth+repr(x)[:300])
with open('out/schema.txt','w') as f:
    import sys; sys.stdout=f; show(d)
PY
head -c 6000 out/meanings.json > out/sample.json
ls -la out
