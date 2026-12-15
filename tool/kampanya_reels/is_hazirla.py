# -*- coding: utf-8 -*-
"""Sunucudan gelen iş paketini (JSON, görseller base64) is.json + PNG dosyalarına açar.
  python is_hazirla.py paket.json klasor"""
import base64, json, os, re, sys

paket = json.load(open(sys.argv[1], encoding="utf-8"))
if not paket.get("ok"):
    raise SystemExit("iş paketi alınamadı: " + str(paket.get("error")))
k = sys.argv[2]
os.makedirs(k, exist_ok=True)
veri = paket["kampanya"]
for i, u in enumerate(veri["urunler"]):
    b = u.pop("gorsel_b64", "")
    u["gorsel"] = ""
    if b:
        ad = f"u{i}.png"
        open(os.path.join(k, ad), "wb").write(base64.b64decode(b))
        u["gorsel"] = ad
json.dump(veri, open(os.path.join(k, "is.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("ürünler:", ", ".join(re.sub(r"\s+", " ", u["ad"])[:40] for u in veri["urunler"]))
