# -*- coding: utf-8 -*-
"""Gunluk Reels kapagi (VIDEO_FORMATI 7: ust kucuk hap, iki renkli dev baslik, ortada tek cizim, altta cagri).
Onemli icerik 3:4 profil izgarasi kirpmasinda (y 240-1680) kalir.
  python kapak.py secilen.json --tarih 2026-12-14 --font klasor --cikti kapak.jpg [--tur a|b|c]
"""
import argparse, datetime as dt, json, os, sys
from PIL import Image, ImageDraw
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gunluk_v2 as g
import motor

W, H = g.W, g.H
AY = ["OCAK", "ŞUBAT", "MART", "NİSAN", "MAYIS", "HAZİRAN", "TEMMUZ", "AĞUSTOS", "EYLÜL", "EKİM", "KASIM", "ARALIK"]


def zemin(pal):
    img = g.manzara(pal, 3.0, ufuk=1060)
    img.alpha_composite(g._karartma())
    return img


def kapak_a(veri, tarih, pal):
    """Dev mesafe: en iyi meranin buyuk balik araligi + kesit"""
    m = veri["meralar"][0]
    mn, mx = g.aralik(m["buyuk"])
    p = g.PALETLER[pal]
    img = zemin(pal)
    g.hap(img, f"{tarih.day} {AY[tarih.month - 1]} · BUGÜNÜN 3 MERASI", W / 2, 300, 40, zemin=(255, 255, 255))
    g.yazi(img, "BALIK BUGÜN", W / 2, 450, 150)
    g.yazi(img, "KAÇ METREDE?", W / 2, 610, 160, p["vurgu"])
    g.yazi(img, f"{mn}–{mx} m", W / 2, 830, 250, en_fazla=1000)
    g.kesit(img, m, (130, 1010, W - 130, 1380), 8.639, p["vurgu"])
    motor.balik(img, W * .55, 1250, 150, -1, (20, 24, 32))
    g.hap(img, f"{g.buyut(m['mera'])} · KIYIDAN AÇIĞA", W / 2, 1490, 44, zemin=p["vurgu"])
    g.yazi(img, "KAYDET · SABAH LAZIM OLUR", W / 2, 1620, 64, g.BEYAZ)
    return img


def kapak_b(veri, tarih, pal):
    """Kanca: kayip ani + MESAFEDE damgasi"""
    p = g.PALETLER[pal]
    img = zemin(pal)
    g.hap(img, f"BUGÜN BALIK KAÇ METREDE? · {tarih.day} {AY[tarih.month - 1]}", W / 2, 300, 38, zemin=(255, 255, 255))
    g.yazi(img, "EN UZAĞA ATTIN", W / 2, 500, 170)
    g.yazi(img, "TEK VURUŞ YOK", W / 2, 680, 170, p["vurgu"])
    kat = Image.new("RGBA", (860, 300))
    d = ImageDraw.Draw(kat)
    d.rounded_rectangle([10, 10, 850, 290], 30, outline=g.KIRMIZI, width=18, fill=(255, 255, 255, 235))
    d.text((430, 150), "SORUN MESAFEDE", font=g.font(108), fill=g.KIRMIZI, anchor="mm")
    kat = kat.rotate(-5, expand=True, resample=Image.BICUBIC)
    img.alpha_composite(kat, (int(W / 2 - kat.width / 2), 900))
    g.yazi(img, "3 MERA · 1 DAKİKADAN KISA", W / 2, 1450, 80)
    g.yazi(img, "KAYDET · SABAH LAZIM OLUR", W / 2, 1600, 60, p["vurgu"])
    return img


def kapak_c(veri, tarih, pal):
    """Liste: 3 mera, 3 mesafe"""
    p = g.PALETLER[pal]
    img = zemin(pal)
    g.hap(img, f"{tarih.day} {AY[tarih.month - 1]} · KIYIDAN AV RAPORU", W / 2, 300, 40, zemin=(255, 255, 255))
    g.yazi(img, "BALIK BUGÜN", W / 2, 450, 150)
    g.yazi(img, "KAÇ METREDE?", W / 2, 610, 160, p["vurgu"])
    for i, m in enumerate(veri["meralar"][:3]):
        y = 820 + i * 230
        g.cam(img, [90, y - 95, W - 90, y + 95], koyu=150)
        d = ImageDraw.Draw(img)
        d.ellipse([125, y - 55, 235, y + 55], fill=p["vurgu"])
        d.text((180, y + 2), str(i + 1), font=g.font(84), fill=g.KOYU, anchor="mm")
        d.text((270, y - 40), g.buyut(m["mera"]), font=g.font(72), fill=g.BEYAZ, anchor="lm")
        d.text((270, y + 40), m.get("il", ""), font=g.font(38, "alt"), fill=(225, 225, 225), anchor="lm")
        mn, mx = g.aralik(m["buyuk"])
        d.text((W - 125, y + 4), f"{mn}–{mx} m", font=g.font(96), fill=p["vurgu"], anchor="rm")
    g.yazi(img, "KAYDET · SABAH LAZIM OLUR", W / 2, 1600, 62)
    return img


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("secilen")
    ap.add_argument("--tarih", default=dt.date.today().isoformat())
    ap.add_argument("--font", default=".")
    ap.add_argument("--cikti", default="kapak.jpg")
    ap.add_argument("--tur", default="a")
    a = ap.parse_args()
    g.FONT_DIR = a.font
    veri = json.load(open(a.secilen, encoding="utf-8"))
    tarih = dt.date.fromisoformat(a.tarih)
    pal = g.palet_sirasi(tarih, 11)[0]  # videonun kanca paletiyle ayni: kapak ile ilk kare uyumlu
    img = {"a": kapak_a, "b": kapak_b, "c": kapak_c}[a.tur](veri, tarih, pal)
    img.convert("RGB").save(a.cikti, quality=92)
    print("kapak:", a.cikti, pal)
