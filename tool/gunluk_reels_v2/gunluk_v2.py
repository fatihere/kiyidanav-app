# -*- coding: utf-8 -*-
"""Gunluk "Bugun balik kac metrede?" Reels - Instagram deneme formati (ornek, 14.12.2026).

Girdi : secilen.json (gunluk_reels_test.dart ciktisi: tema + 3 mera)
Cikti : MP4 1080x1920, Ahmet sesi, kelime kelime altyazi, muziksiz, en sonda logo.
Renk  : her sahne ayri palet (12 palet havuzu), ardisik sahne ayni aileden olmaz,
        kanca paleti dunku videonun kanca paletinden farkli (tarihe bagli tohum).
Yazi tipleri yalniz Barlow (CI'da indirilen) -> GitHub Actions'ta da ayni gorunur.

  python gunluk_v2.py secilen.json cikti.mp4 [--tarih 2026-12-14] [--font klasor] [--logo logo.jpg] [--onizle]
"""
import argparse, asyncio, datetime as dt, json, math, os, random, re, subprocess, sys, wave
from functools import lru_cache
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import motor  # seslendirme + kelime zamanlari (Ahmet +26%)

W, H, FPS = 1080, 1920, 30
BEYAZ, KOYU, GRI = (255, 255, 255), (12, 16, 26), (150, 160, 175)
YESIL, KIRMIZI = (46, 199, 112), (236, 72, 62)
HESAP = "@kiyidanav"
FONT_DIR = "."
ARKAPLAN_DIR = None  # gercek atis videosundan cikarilmis kareler (kanca sahnesi)

# ------------------------------------------------------------------ paletler
# aile: ayni ailedeki iki palet art arda gelmez (sicak / soguk / koyu / notr)
PALETLER = {
    "safak":     dict(aile="sicak", gok=[(43, 16, 85), (213, 58, 157), (255, 182, 119)], deniz=[(150, 70, 130), (40, 22, 70)], gunes=(255, 210, 140), kara=(60, 30, 70), vurgu=(255, 214, 64)),
    "turkuaz":   dict(aile="soguk", gok=[(0, 70, 184), (58, 123, 255), (155, 232, 255)], deniz=[(0, 180, 219), (0, 48, 94)], gunes=(255, 246, 194), kara=(24, 70, 60), vurgu=(255, 230, 0)),
    "altin":     dict(aile="sicak", gok=[(20, 30, 70), (192, 57, 43), (247, 183, 51)], deniz=[(150, 60, 66), (16, 20, 46)], gunes=(255, 226, 154), kara=(40, 22, 30), vurgu=(46, 242, 197)),
    "gece":      dict(aile="koyu", gok=[(2, 3, 26), (15, 28, 92), (46, 76, 168)], deniz=[(14, 50, 110), (1, 5, 20)], gunes=(244, 241, 208), kara=(6, 10, 30), vurgu=(92, 255, 201), ay=True),
    "zumrut":    dict(aile="soguk", gok=[(10, 90, 90), (40, 170, 150), (190, 240, 210)], deniz=[(20, 160, 130), (4, 50, 50)], gunes=(240, 255, 220), kara=(20, 60, 40), vurgu=(255, 196, 0)),
    "mercan":    dict(aile="sicak", gok=[(255, 94, 98), (255, 153, 102), (255, 222, 170)], deniz=[(230, 110, 110), (90, 30, 60)], gunes=(255, 245, 210), kara=(110, 50, 60), vurgu=(255, 255, 255)),
    "lavanta":   dict(aile="notr", gok=[(70, 60, 140), (150, 120, 210), (230, 200, 240)], deniz=[(120, 100, 190), (30, 24, 70)], gunes=(255, 235, 250), kara=(50, 40, 90), vurgu=(255, 220, 90)),
    "sis":       dict(aile="notr", gok=[(90, 110, 120), (150, 170, 175), (215, 225, 225)], deniz=[(110, 135, 140), (30, 45, 52)], gunes=(240, 245, 240), kara=(60, 75, 80), vurgu=(255, 120, 60)),
    "okyanus":   dict(aile="koyu", gok=[(8, 30, 60), (20, 80, 140), (110, 170, 210)], deniz=[(16, 90, 150), (2, 18, 40)], gunes=(220, 240, 255), kara=(10, 30, 45), vurgu=(255, 200, 40)),
    "limon":     dict(aile="soguk", gok=[(40, 120, 200), (120, 200, 230), (240, 250, 200)], deniz=[(40, 170, 200), (10, 70, 110)], gunes=(255, 255, 210), kara=(50, 100, 60), vurgu=(255, 90, 60)),
    "bakir":     dict(aile="sicak", gok=[(60, 30, 20), (170, 80, 40), (240, 170, 100)], deniz=[(140, 70, 40), (30, 16, 12)], gunes=(255, 220, 170), kara=(50, 26, 18), vurgu=(120, 230, 255)),
    "firtina":   dict(aile="koyu", gok=[(27, 35, 43), (58, 71, 83), (108, 122, 137)], deniz=[(29, 63, 68), (7, 20, 23)], gunes=(207, 216, 220), kara=(20, 26, 30), vurgu=(255, 90, 78)),
}


def palet_sirasi(tarih, adet):
    """tarihe bagli karisik sira: ardisik sahneler farkli aile; kanca dunden farkli"""
    def sira(gun):
        r = random.Random(gun.toordinal() * 7919)
        adlar = [a for a in PALETLER if a != "firtina"]
        sonuc = []
        while len(sonuc) < adet:
            r.shuffle(adlar)
            for a in adlar:
                if len(sonuc) >= adet:
                    break
                if sonuc and PALETLER[sonuc[-1]]["aile"] == PALETLER[a]["aile"]:
                    continue
                if a in sonuc[-4:]:
                    continue
                sonuc.append(a)
        return sonuc
    bugun, dun = sira(tarih), sira(tarih - dt.timedelta(days=1))
    if bugun[0] == dun[0]:
        bugun[0], bugun[1] = bugun[1], bugun[0]
        if len(bugun) > 2 and PALETLER[bugun[1]]["aile"] == PALETLER[bugun[2]]["aile"]:
            bugun[1], bugun[2] = bugun[2], bugun[1]
    return bugun


# ------------------------------------------------------------------ yazi
@lru_cache(maxsize=None)
def font(boy, tur="baslik"):
    ad = {"baslik": "BarlowCondensed-ExtraBold.ttf", "kalin": "BarlowCondensed-Bold.ttf",
          "alt": "Barlow-SemiBold.ttf", "ince": "Barlow-Medium.ttf"}[tur]
    return ImageFont.truetype(os.path.join(FONT_DIR, ad), boy)


def yazi(img, metin, x, y, boy, renk=BEYAZ, t=1.0, tur="baslik", golge=True, en_fazla=980):
    if t <= 0:
        return
    f = font(boy, tur)
    while f.getlength(metin) > en_fazla and boy > 20:
        boy -= 4
        f = font(boy, tur)
    u = min(t, 1.0) - 1
    olcek = 1 + 2.2 * u ** 3 + 1.2 * u ** 2
    k = f.getbbox(metin)
    kat = Image.new("RGBA", (k[2] - k[0] + 30, k[3] - k[1] + 30))
    d = ImageDraw.Draw(kat)
    if golge:
        d.text((18 - k[0], 20 - k[1]), metin, font=f, fill=(0, 0, 0, 140))
    d.text((12 - k[0], 12 - k[1]), metin, font=f, fill=renk)
    if abs(olcek - 1) > .002:
        kat = kat.resize((max(int(kat.width * olcek), 1), max(int(kat.height * olcek), 1)), Image.LANCZOS)
    img.alpha_composite(kat, (int(x - kat.width / 2), int(y - kat.height / 2)))


def hap(img, metin, x, y, boy=40, zemin=(255, 214, 64), renk=KOYU, t=1.0, tur="kalin"):
    if t <= 0:
        return
    f = font(boy, tur)
    g = f.getlength(metin) + boy * 1.4
    yuk = boy * 1.7 * motor.yumusak(t * 2)
    if yuk < 6:
        return
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([x - g / 2, y - yuk / 2, x + g / 2, y + yuk / 2], yuk / 2, fill=zemin)
    if t > .3:
        d.text((x, y), metin, font=f, fill=renk, anchor="mm")


def cam(img, kutu, r=34, koyu=120):
    kat = Image.new("RGBA", img.size)
    ImageDraw.Draw(kat).rounded_rectangle(kutu, r, fill=(0, 0, 0, koyu), outline=(255, 255, 255, 60), width=3)
    img.alpha_composite(kat)


# ------------------------------------------------------------------ arka plan (palete gore)
def _gecis(yuk, duraklar, en=W):
    y = np.linspace(0, 1, yuk)
    k = [d[0] for d in duraklar]
    g = np.stack([np.interp(y, k, [d[1][i] for d in duraklar]) for i in range(3)], 1)
    return np.repeat(g[:, None, :], en, 1)


def _gurultu(en, boy, hx, hy, tohum):
    r = np.random.RandomState(tohum)
    k = Image.fromarray((r.rand(max(boy // hy, 2), max(en // hx, 2)) * 255).astype(np.uint8))
    return np.asarray(k.resize((en, boy), Image.BICUBIC), np.float32) / 255 - .5


@lru_cache(maxsize=None)
def gok(ad, ufuk):
    p = PALETLER[ad]
    g = _gecis(ufuk, [(0, p["gok"][0]), (.55, p["gok"][1]), (1, p["gok"][2])])
    im = Image.fromarray(g.astype(np.uint8), "RGB").convert("RGBA")
    # gunes / ay parlamasi
    gx, gy = (W * .8, ufuk * .5) if p.get("ay") else (W * .8, ufuk * .88)
    yy, xx = np.mgrid[0:ufuk, 0:W]
    r = np.hypot(xx - gx, yy - gy)
    par = np.clip(1 - r / 520, 0, 1) ** 2 * (110 if p.get("ay") else 170)
    kat = Image.new("RGBA", (W, ufuk), p["gunes"] + (0,))
    kat.putalpha(Image.fromarray(par.astype(np.uint8)))
    im.alpha_composite(kat)
    d = ImageDraw.Draw(im)
    if p.get("ay"):
        d.ellipse([gx - 46, gy - 46, gx + 46, gy + 46], fill=p["gunes"])
        d.ellipse([gx - 22, gy - 56, gx + 62, gy + 30], fill=p["gok"][1])
        rr = random.Random(3)
        for _ in range(90):
            x, y = rr.uniform(0, W), rr.uniform(0, ufuk * .8)
            c = rr.choice([1, 1, 2])
            d.ellipse([x - c, y - c, x + c, y + c], fill=(255, 255, 240))
    else:
        d.ellipse([gx - 60, gy - 60, gx + 60, gy + 60], fill=p["gunes"])
    # bulut
    bulut = np.clip((_gurultu(W, ufuk, 260, 90, 5) * 1.3 + _gurultu(W, ufuk, 70, 26, 6) * .8 - .18) * 2.4, 0, 1)
    bulut *= np.clip(1 - np.abs(np.linspace(0, 1, ufuk) - .45) * 1.8, 0, 1)[:, None]
    bk = tuple(min(255, int(c * .6 + 255 * .4)) for c in p["gok"][2])
    kat = Image.new("RGBA", (W, ufuk), bk + (0,))
    kat.putalpha(Image.fromarray((bulut * 170).astype(np.uint8)))
    im.alpha_composite(kat)

    def tepe(x, taban, yuk, faz):
        return taban - yuk * (.6 + .22 * math.sin(x / 190 + faz) + .12 * math.sin(x / 67 + faz * 2) + .05 * math.sin(x / 23))
    uzak = tuple(int(a * .55 + b * .45) for a, b in zip(p["kara"], p["gok"][2]))
    d.polygon([(0, ufuk)] + [(x, tepe(x, ufuk, 130, 1.2 + len(ad))) for x in range(0, W + 6, 6)] + [(W, ufuk)], fill=uzak)
    d.polygon([(0, ufuk)] + [(x, tepe(x, ufuk, 80, 4.1 + len(ad))) for x in range(0, W + 6, 6)] + [(W, ufuk)], fill=p["kara"])
    return im.filter(ImageFilter.GaussianBlur(.6))


@lru_cache(maxsize=None)
def _deniz_taban(ad, ufuk, alt):
    p = PALETLER[ad]
    ust = tuple(int(a * .6 + b * .4) for a, b in zip(p["deniz"][0], p["gok"][2]))
    return _gecis(alt - ufuk, [(0, ust), (.15, p["deniz"][0]), (1, p["deniz"][1])]).astype(np.float32)


def deniz(ad, ufuk, alt, t):
    import bogaz_doku as bd
    taban = _deniz_taban(ad, ufuk, alt)
    u, v = bd._harita(ufuk, alt)
    d = bd.dalga_dokusu()
    a = d[(v + int(t * 38)) & 1023, (u + int(t * 22)) & 1023]
    b = d[(v - int(t * 25) + 311) & 1023, (u - int(t * 31) + 97) & 1023]
    h = a + b
    guc = np.linspace(.45, 1.0, alt - ufuk, dtype=np.float32)[:, None]
    isik = np.clip(h - .24, 0, 1) * 140 * guc
    golge = np.clip(-h - .1, 0, 1) * 46 * guc
    gun = np.array(PALETLER[ad]["gunes"], np.float32) / 255
    rgb = taban + (isik - golge)[:, :, None] * gun + (h * 22 * guc)[:, :, None]
    return Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB")


def manzara(ad, t, ufuk=760):
    img = Image.new("RGBA", (W, H))
    img.paste(gok(ad, ufuk), (0, 0))
    img.paste(deniz(ad, ufuk, H, t), (0, ufuk))
    return img


@lru_cache(maxsize=None)
def _su_alti_taban(ad):
    p = PALETLER[ad]
    return Image.fromarray(_gecis(H, [(0, p["deniz"][0]), (.5, tuple(int((a + b) / 2) for a, b in zip(*p["deniz"]))),
                                      (1, p["deniz"][1])]).astype(np.uint8), "RGB").convert("RGBA")


def su_alti(ad, t):
    img = _su_alti_taban(ad).copy()
    kat = Image.new("RGBA", (W // 4, H // 4))
    d = ImageDraw.Draw(kat)
    for i, (x0, g) in enumerate([(30, 16), (90, 9), (150, 22), (215, 11)]):
        x = x0 + 10 * math.sin(t * .5 + i * 1.7)
        d.polygon([(x, 0), (x + g, 0), (x + g - 70, 480), (x - 115, 480)], fill=PALETLER[ad]["gunes"] + (22,))
    img.alpha_composite(kat.resize((W, H), Image.BILINEAR))
    d = ImageDraw.Draw(img)
    r_ = random.Random(7)
    for _ in range(26):
        x, y0, r, hiz = r_.randrange(W), r_.randrange(H), r_.choice([3, 4, 6, 8]), r_.uniform(30, 90)
        y = (y0 - t * hiz) % H
        d.ellipse([x - r, y - r, x + r, y + r], outline=(255, 255, 255, 90), width=2)
    return img


# ------------------------------------------------------------------ sayi -> yazi (ses icin)
BIR = ["", "bir", "iki", "üç", "dört", "beş", "altı", "yedi", "sekiz", "dokuz"]
ON = ["", "on", "yirmi", "otuz", "kırk", "elli", "altmış", "yetmiş", "seksen", "doksan"]


def okunus(n):
    n = int(n)
    if n == 0:
        return "sıfır"
    s = []
    if n >= 100:
        s.append(("" if n // 100 == 1 else BIR[n // 100] + " ") + "yüz")
        n %= 100
    if n >= 10:
        s.append(ON[n // 10])
        n %= 10
    if n:
        s.append(BIR[n])
    return " ".join(s)


def aralik(metin):
    """'20–60 m' -> (20, 60)"""
    s = [int(x) for x in re.findall(r"\d+", metin or "")]
    return (s[0], s[1]) if len(s) >= 2 else ((s[0], s[0]) if s else (0, 0))


def takim_okunus(takim):
    t = takim.replace("·", ",").replace("Surfcasting", "surf kasting").replace("LRF", "el ar ef")
    return re.sub(r"(\d+)\s*[–-]\s*(\d+)\s*g", lambda m: f"{okunus(m[1])} ile {okunus(m[2])} gram", t)


def kelime(ekran, soylenen):
    """motor formati: EKRAN|soylenen_kelimeler (bosluk -> _)"""
    return f"{ekran}|{soylenen.replace(' ', '_')}"


# ------------------------------------------------------------------ cizimler
def kesit(img, mera, kutu, t, vurgu):
    """deniz tabani kesiti; buyuk balik bandi parlar"""
    x0, y0, x1, y1 = kutu
    prof = [(float(a), abs(float(b))) for a, b in (mera.get("kesit") or [])]
    mn, mx = aralik(mera.get("buyuk"))
    uzun = max(mx * 1.35, 80, max((p[0] for p in prof), default=0) if prof else 0)
    uzun = min(uzun, max(mx * 1.6, 120))
    if not prof:
        prof = [(0, 0), (uzun, 12)]
    prof = [p for p in prof if p[0] <= uzun] or prof[:2]
    if prof[-1][0] < uzun:
        prof.append((uzun, prof[-1][1]))
    derin = max(max(p[1] for p in prof) * 1.15, 6)
    su = y0 + 40

    def X(m):
        return x0 + (x1 - x0) * m / uzun

    def Y(dd):
        return su + (y1 - su - 10) * dd / derin
    cam(img, [x0 - 20, y0 - 20, x1 + 20, y1 + 20], koyu=110)
    d = ImageDraw.Draw(img)
    # su
    kat = Image.new("RGBA", img.size)
    ImageDraw.Draw(kat).rectangle([x0, su, x1, y1], fill=(120, 200, 255, 40))
    img.alpha_composite(kat)
    d = ImageDraw.Draw(img)
    # bant
    g = motor.yumusak((t - .3) / .6)
    if g > 0:
        bx0, bx1 = X(mn), X(mn + (mx - mn) * g)
        kat = Image.new("RGBA", img.size)
        ImageDraw.Draw(kat).rectangle([bx0, su, bx1, y1], fill=vurgu + (int(110 + 40 * math.sin(t * 6)),))
        img.alpha_composite(kat)
        d = ImageDraw.Draw(img)
    # taban
    nok = [(X(a), Y(b)) for a, b in prof]
    d.polygon([(x0, y1)] + nok + [(x1, y1)], fill=(214, 186, 132))
    d.line(nok, fill=(120, 90, 50), width=5)
    d.line([(x0, su), (x1, su)], fill=(255, 255, 255, 200), width=4)
    # kiyi + olta atisi
    d.ellipse([x0 - 14, su - 70, x0 + 14, su - 42], fill=KOYU)
    d.line([(x0, su - 42), (x0, su)], fill=KOYU, width=10)
    at = motor.yumusak(t / .8)
    hedef = X((mn + mx) / 2)
    if at > 0:
        nx = x0 + (hedef - x0) * at
        ny = su - 140 * math.sin(math.pi * at)
        d.line([(x0 + 4, su - 60), (nx, ny)], fill=(255, 255, 255, 220), width=3)
        if at >= 1:
            d.line([(hedef, su), (hedef, Y(np.interp((mn + mx) / 2, [p[0] for p in prof], [p[1] for p in prof])) - 8)],
                   fill=(255, 255, 255, 160), width=2)
    # olcek
    f = font(30, "alt")
    for m in (0, mn, mx):
        d.text((X(m), y1 + 8), f"{m} m", font=f, fill=BEYAZ, anchor="mt")
    if g > .8:
        hap(img, f"BÜYÜK BALIK {mn}–{mx} m", (X(mn) + X(mx)) / 2, su - 34, 34, zemin=vurgu, t=(g - .8) * 5)


# ------------------------------------------------------------------ sahneler
def sahneler(veri, tarih, logo):
    m = veri["meralar"][:3]
    pal = palet_sirasi(tarih, 11)
    gun = ["PAZARTESİ", "SALI", "ÇARŞAMBA", "PERŞEMBE", "CUMA", "CUMARTESİ", "PAZAR"][tarih.weekday()]
    ay = ["OCAK", "ŞUBAT", "MART", "NİSAN", "MAYIS", "HAZİRAN", "TEMMUZ", "AĞUSTOS", "EYLÜL", "EKİM", "KASIM", "ARALIK"][tarih.month - 1]
    tarih_y = f"{tarih.day} {ay} · {gun}"
    S = []

    def ekle(ad, metin, ciz, p, en_az=0.0, ek=0.0, tur="manzara"):
        S.append(dict(ad=ad, metin=metin, ciz=ciz, palet=p, en_az=en_az, ek=ek, tur=tur))

    # 1 KANCA
    def c_kanca(img, t, s):
        hap(img, tarih_y, W / 2, 250, 34, zemin=(255, 255, 255), t=t * 3)
        yazi(img, "EN UZAĞA ATTIN", W / 2, 430, 150, t=(t - s.an(0) + .1) * 4)
        yazi(img, "TEK VURUŞ YOK", W / 2, 590, 150, PALETLER[s.palet]["vurgu"], t=(t - s.an(5)) * 4)
        if t > s.an(8):
            yazi(img, "BALIK DİBİNDEYDİ", W / 2, 790, 110, BEYAZ, t=(t - s.an(8)) * 4)
    ekle("kanca", "Sabah erkenden meraya indin. Kurşunu en uzağa attın. Üç saat, tek vuruş yok. "
         "Oysa balık, ayağının dibindeydi.", c_kanca, pal[0], tur="video" if ARKAPLAN_DIR else "manzara")

    # 2 TESHIS
    def c_teshis(img, t, s):
        yazi(img, "SORUN YEMDE DEĞİL", W / 2, 520, 120, t=(t - s.an(0)) * 4)
        g = motor.yumusak((t - s.an(3)) * 4)
        if g > 0:
            kat = Image.new("RGBA", (760, 230))
            dd = ImageDraw.Draw(kat)
            dd.rounded_rectangle([8, 8, 752, 222], 24, outline=KIRMIZI, width=14)
            dd.text((380, 118), "MESAFEDE", font=font(150), fill=KIRMIZI, anchor="mm")
            kat = kat.rotate(-6, expand=True, resample=Image.BICUBIC)
            o = 1 + 1.2 * (1 - g)
            kat = kat.resize((int(kat.width * o), int(kat.height * o)), Image.LANCZOS)
            img.alpha_composite(kat, (int(W / 2 - kat.width / 2), int(820 - kat.height / 2)))
    ekle("teshis", "Sorun yemde değil, mesafede.", c_teshis, pal[1], tur="su")

    # 3 SOZ
    def c_soz(img, t, s):
        yazi(img, "BUGÜN BALIK", W / 2, 420, 170, t=(t - s.an(0)) * 4)
        yazi(img, "KAÇ METREDE?", W / 2, 600, 170, PALETLER[s.palet]["vurgu"], t=(t - s.an(2)) * 4)
        if t > s.an(5):
            hap(img, "3 MERA · 1 DAKİKADAN KISA", W / 2, 800, 46, t=(t - s.an(5)) * 3)
    ekle("soz", "Bugün balık kaç metrede? Üç merayı bir dakikadan kısa sürede anlatıyorum.", c_soz, pal[2])

    # 4 NEDEN
    def c_neden(img, t, s):
        yazi(img, "MESAFEYİ NE BELİRLER?", W / 2, 330, 96, t=t * 4)
        ogeler = [("RÜZGÂR", "kıyıya yem taşır", 2), ("DALGA", "dibi bulandırır", 3), ("TABAN", "balığın saklandığı yer", 5)]
        for i, (b, a, k) in enumerate(ogeler):
            tt = (t - s.an(k)) * 3
            if tt <= 0:
                continue
            y = 560 + i * 230
            cam(img, [120, y - 90, W - 120, y + 90])
            yazi(img, b, W / 2, y - 25, 84, PALETLER[s.palet]["vurgu"], t=tt)
            ImageDraw.Draw(img).text((W / 2, y + 48), a, font=font(40, "alt"), fill=BEYAZ, anchor="mm")
    ekle("neden", "Rüzgâr, dalga ve deniz tabanı, balığın kıyıya ne kadar yaklaşacağını belirler.", c_neden, pal[3], tur="su")

    # 5-7 MERALAR
    say = ["Bir", "İki", "Üç"]
    for i, mm in enumerate(m):
        mn, mx = aralik(mm.get("buyuk"))
        k1, k2 = aralik(mm.get("kucuk"))
        yer = mm["mera"] + (f", {mm['il']}" if mm.get("il") and mm["il"] not in mm["mera"] else "")
        metin = (f"{say[i]}: {mm['mera']}. "
                 + "Büyük " + kelime("balık", "balık") + " "
                 + kelime(f"{mn}–{mx}", f"{okunus(mn)} ile {okunus(mx)}") + " metrede. "
                 + "Küçük balık " + kelime(f"{k1}–{k2}", f"{okunus(k1)} ile {okunus(k2)}") + " metrede. "
                 + "Takım: " + " ".join(kelime(e, o) for e, o in _takim_parca(mm.get("takim", ""))) + ".")

        def c_mera(img, t, s, mm=mm, i=i, yer=yer):
            p = PALETLER[s.palet]
            # ilerleme cizgileri
            for j in range(3):
                ImageDraw.Draw(img).rounded_rectangle([300 + j * 165, 200, 450 + j * 165, 212], 6,
                                                      fill=p["vurgu"] if j == i else (255, 255, 255, 110))
            g = motor.yumusak(t * 3)
            ImageDraw.Draw(img).ellipse([90, 250, 190, 350], fill=p["vurgu"])
            ImageDraw.Draw(img).text((140, 302), str(i + 1), font=font(80), fill=KOYU, anchor="mm")
            ImageDraw.Draw(img).text((215, 268), f"ADIM {i + 1} / 3 · PUAN {mm.get('puan', '')}", font=font(38, "kalin"), fill=BEYAZ)
            ImageDraw.Draw(img).text((215, 312), yer.upper(), font=font(34, "alt"), fill=(235, 235, 235))
            yazi(img, mm["mera"].upper(), W / 2, 470, 150, t=g)
            kesit(img, mm, (110, 620, W - 110, 1060), t - s.an(3), p["vurgu"])
            ins = s.an(len(s.kelimeler) - 4) if s.kelimeler else 99
            if t > ins:
                hap(img, mm.get("takim", ""), W / 2, 1205, 44, zemin=BEYAZ, t=(t - ins) * 3)
        ekle(f"mera{i + 1}", metin, c_mera, pal[4 + i], ek=.2, tur="manzara_ust")

    # 8 SON KONTROL
    en = m[0]

    def c_kontrol(img, t, s):
        yazi(img, "SON KONTROL", W / 2, 300, 130, PALETLER[s.palet]["vurgu"], t=t * 4)
        cam(img, [90, 430, W - 90, 690])
        motor.isaret(img, 200, 560, True, (t - s.an(2)) * 3)
        yazi(img, "RÜZGÂR YÜZÜNE", 590, 520, 70, t=(t - s.an(2)) * 3, en_fazla=640)
        yazi(img, "KURŞUNU AĞIRLAŞTIR", 590, 610, 62, t=(t - s.an(5)) * 3, en_fazla=640)
        cam(img, [90, 740, W - 90, 1000])
        k = 9
        motor.isaret(img, 200, 870, False, (t - s.an(k)) * 3)
        yazi(img, "DALGA SERTSE", 590, 830, 70, t=(t - s.an(k)) * 3, en_fazla=640)
        yazi(img, "KAYAYA ÇIKMA", 590, 920, 62, t=(t - s.an(k + 2)) * 3, en_fazla=640)
    ekle("kontrol", "Son kontrol: rüzgâr yüzüne esiyorsa kurşunu bir boy ağırlaştır. "
         "Dalga sertse kayaya çıkma.", c_kontrol, pal[7], tur="su")

    # 9 KAYDET + SORU
    def c_kaydet(img, t, s):
        yazi(img, "KAYDET", W / 2, 360, 190, PALETLER[s.palet]["vurgu"], t=t * 4)
        yazi(img, "SABAH LAZIM OLUR", W / 2, 520, 90, t=(t - s.an(1)) * 4)
        k = 5
        if t > s.an(k):
            cam(img, [110, 650, W - 110, 980])
            yazi(img, "KENDİ MERANI GÖR", W / 2, 740, 86, t=(t - s.an(k)) * 3)
            hap(img, "KIYIDANAV · ÜCRETSİZ", W / 2, 880, 50, t=(t - s.an(k + 2)) * 3)
    ekle("kaydet", "Kaydet, sabah lazım olur. Kendi meranı ücretsiz KıyıdanAv uygulamasında gör.", c_kaydet, pal[8])

    # 10 SONRAKI
    def c_sonraki(img, t, s):
        yazi(img, "BİR SONRAKİ KONU", W / 2, 520, 130, t=t * 4)
        yazi(img, "NE OLSUN?", W / 2, 680, 150, PALETLER[s.palet]["vurgu"], t=(t - s.an(3)) * 4)
        if t > s.an(5):
            hap(img, "YORUMLARA YAZ", W / 2, 880, 54, zemin=BEYAZ, t=(t - s.an(5)) * 3)
    ekle("sonraki", "Bir sonraki konu ne olsun? Yorumlara yaz.", c_sonraki, pal[9], ek=.3)

    # 11 LOGO
    def c_logo(img, t, s):
        img.paste((255, 255, 255, 255), [0, 0, W, H])
        if logo:
            g = .9 + .1 * motor.yumusak(t * 2.5)
            lg = logo.resize((int(820 * g), int(820 * g * logo.height / logo.width)), Image.LANCZOS)
            img.alpha_composite(lg, (int(W / 2 - lg.width / 2), int(H / 2 - lg.height / 2)))
    ekle("logo", "", c_logo, pal[10], en_az=2.0, tur="logo")
    return S


def aciklama_metni(veri, tarih):
    """Instagram aciklamasi: kanca, 3 mera, son kontrol, soru, kaydet, uygulama, 5 etiket"""
    ay = ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran", "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"][tarih.month - 1]
    sayi = ["1️⃣", "2️⃣", "3️⃣"]
    m = veri["meralar"][:3]
    satir = []
    for i, mm in enumerate(m):
        yer = mm["mera"] + (f" ({mm['il']})" if mm.get("il") and mm["il"] not in mm["mera"] else "")
        mn, mx = aralik(mm.get("buyuk"))
        takim = f" ({mm['takim'].replace(' · ', ', ')})" if mm.get("takim") else ""
        satir.append(f"{sayi[i]} {yer}: büyük balık {mn}–{mx} m{takim}")
    return "\n".join([
        f"🎣 BUGÜN BALIK KAÇ METREDE? ({tarih.day} {ay})", "",
        f"En uzağa attın, tek vuruş yok mu? Sorun yemde değil, mesafede. Bugün {len(m)} merada büyük balığın beklediği mesafe:", "",
        *satir, "",
        "✅ Rüzgâr yüzüne esiyorsa kurşunu bir boy ağırlaştır.",
        "❌ Dalga sertse kayaya çıkma.", "",
        "Bir sonraki konu ne olsun? Yorumlara yaz 👇",
        "📌 Kaydet, sabah lazım olur. Balık arkadaşına gönder.",
        "Kendi meran için ücretsiz KıyıdanAv uygulaması: link profilde.", "",
        "#balıkavı #kıyıdanav #surfcasting #lrf #balıkçılık"])


def _takim_parca(takim):
    """'Spin · 30–60 g' -> ekran/okunus kelime ciftleri"""
    sonuc = []
    for p in takim.replace("·", " · ").split():
        if p == "·":
            continue
        m_ = re.fullmatch(r"(\d+)[–-](\d+)", p)
        if m_:
            sonuc.append((p, f"{okunus(m_[1])} ile {okunus(m_[2])}"))
        elif p == "g":
            sonuc.append((p, "gram"))
        elif p.lower() == "surfcasting":
            sonuc.append((p, "surf kasting"))
        elif p.upper() == "LRF":
            sonuc.append((p, "el ar ef"))
        else:
            sonuc.append((p, p))
    return sonuc


# ------------------------------------------------------------------ kare + altyazi
def altyazi(img, s, t):
    obek = None
    for o in s.obekler:
        if t >= o[0][1] - .08:
            obek = o
    if obek is None:
        return
    f = font(54, "baslik")
    satirlar, satir, g = [], [], 0
    for k in obek:
        gen = f.getlength(k[0] + " ")
        if satir and g + gen > 860:
            satirlar.append(satir)
            satir, g = [], 0
        satir.append(k)
        g += gen
    satirlar.append(satir)
    yuk = 72
    en = max(f.getlength(" ".join(k[0] for k in sa)) for sa in satirlar)
    ust = 1385 - len(satirlar) * yuk / 2
    kat = Image.new("RGBA", img.size)
    ImageDraw.Draw(kat).rounded_rectangle([W / 2 - en / 2 - 34, ust - 16, W / 2 + en / 2 + 34, ust + len(satirlar) * yuk + 12],
                                          28, fill=(6, 10, 20, 215))
    img.alpha_composite(kat)
    d = ImageDraw.Draw(img)
    vurgu = PALETLER[s.palet]["vurgu"]
    for i, sa in enumerate(satirlar):
        x = W / 2 - f.getlength(" ".join(k[0] for k in sa)) / 2
        for ekran, bas, bit in sa:
            renk = GRI if t < bas - .02 else (vurgu if t < bit else BEYAZ)
            d.text((x, ust + i * yuk + yuk / 2), ekran, font=f, fill=renk, anchor="lm")
            x += f.getlength(ekran + " ")


def kare(s, t, genel_t, toplam):
    if s.tur == "video":
        img = video_kare(int(t * FPS)).copy()
        img.alpha_composite(_video_karartma())
    elif s.tur == "su":
        img = su_alti(s.palet, genel_t)
    elif s.tur == "logo":
        img = Image.new("RGBA", (W, H), (255, 255, 255, 255))
    else:
        img = manzara(s.palet, genel_t, ufuk=1180 if s.tur == "manzara_ust" else 900)
        # yazilar okunsun: ust kisma hafif karartma
        img.alpha_composite(_karartma())
    s.ciz(img, t, s)
    if s.tur != "logo":
        ImageDraw.Draw(img).text((W / 2, 130), HESAP, font=font(34, "alt"), fill=(255, 255, 255, 200), anchor="mm")
        altyazi(img, s, t)
        ImageDraw.Draw(img).rectangle([0, 0, int(W * genel_t / toplam), 9], fill=PALETLER[s.palet]["vurgu"])
    # sahne girisi: 6 karelik renk gecisi (zemin degisimi sert olmasin)
    return img.convert("RGB")


@lru_cache(maxsize=4)
def video_kare(n):
    dosyalar = sorted(os.listdir(ARKAPLAN_DIR))
    n = min(n, len(dosyalar) - 1)  # video bitince son karede kalir
    return Image.open(os.path.join(ARKAPLAN_DIR, dosyalar[n])).convert("RGBA").resize((W, H))


@lru_cache(maxsize=1)
def _video_karartma():
    # gokyuzu parlak: baslik bolgesi ve altyazi bolgesi koyulastirilir, kisi (orta) acik kalir
    a = np.clip(np.interp(np.arange(H), [0, 300, 850, 1000, 1250, 1500, H], [150, 120, 90, 25, 40, 130, 150]), 0, 255).astype(np.uint8)
    kat = Image.new("RGBA", (W, H), (6, 14, 28, 0))
    kat.putalpha(Image.fromarray(np.repeat(a[:, None], W, 1)))
    return kat


@lru_cache(maxsize=1)
def _karartma():
    a = np.clip(np.interp(np.arange(H), [0, 1100, 1500, H], [95, 40, 70, 30]), 0, 255).astype(np.uint8)
    kat = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    kat.putalpha(Image.fromarray(np.repeat(a[:, None], W, 1)))
    return kat


# ------------------------------------------------------------------ uretim
_IS = None


def _kare_is(is_):
    """tek kare (paralel uretim icin bagimsiz): sahne basindaki 6 kare onceki sahnenin son karesiyle harmanlanir"""
    i, n, gecen = is_
    sahne, toplam = _IS
    s = sahne[i]
    fr = kare(s, n / FPS, gecen + n / FPS, toplam)
    if i > 0 and n < 6:
        o = sahne[i - 1]
        son = round(o.sure * FPS) - 1
        fr = Image.blend(kare(o, son / FPS, gecen - o.sure + son / FPS, toplam), fr, (n + 1) / 7)
    return fr.tobytes()


def uret(tanimlar, cikti, onizle=False):
    klasor = os.path.join(os.path.dirname(os.path.abspath(cikti)), "ses")
    os.makedirs(klasor, exist_ok=True)
    sahne = []
    for d in tanimlar:
        s = motor.Sahne(d)
        s.palet, s.tur = d["palet"], d["tur"]
        sahne.append(s)

    async def hepsi():
        return [await motor.seslendir(s, klasor) for s in sahne]
    wavlar = asyncio.run(hepsi())
    for s in sahne:
        s.sure = round(s.sure * FPS) / FPS
    toplam = sum(s.sure for s in sahne)
    print("paletler:", " ".join(f"{s.ad}={s.palet}" for s in sahne))
    print("sureler:", " ".join(f"{s.ad}={s.sure:.1f}" for s in sahne), f"| toplam {toplam:.1f} sn")

    if onizle:
        sut = 6
        sayfa = Image.new("RGB", (300 * sut, 534 * math.ceil(len(sahne) / sut)))
        gecen = 0
        for i, s in enumerate(sahne):
            t = s.sure * .75
            sayfa.paste(kare(s, t, gecen + t, toplam).resize((300, 534), Image.LANCZOS), (i % sut * 300, i // sut * 534))
            gecen += s.sure
        sayfa.save(os.path.join(os.path.dirname(os.path.abspath(cikti)), "onizleme.jpg"), quality=88)
        return sahne

    parcalar = []
    for s, w in zip(sahne, wavlar):
        p = np.zeros(round(s.sure * 48000), np.int16)
        if w:
            with wave.open(w) as f:
                x = np.frombuffer(f.readframes(f.getnframes()), np.int16)
            p[:min(len(x), len(p))] = x[:len(p)]
        parcalar.append(p)
    tum = os.path.join(klasor, "tum.wav")
    with wave.open(tum, "wb") as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(48000)
        f.writeframes(np.concatenate(parcalar).tobytes())

    ff = subprocess.Popen(
        ["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS),
         "-i", "-", "-i", tum, "-af", "loudnorm=I=-14:TP=-1.5:LRA=7", "-c:v", "libx264", "-profile:v", "high",
         "-crf", "19", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "160k", "-ar", "48000", "-ac", "2",
         "-movflags", "+faststart", cikti], stdin=subprocess.PIPE)
    global _IS
    isler, gecen = [], 0.0
    for i, s in enumerate(sahne):
        for n in range(round(s.sure * FPS)):
            isler.append((i, n, gecen))
        gecen += s.sure
    _IS = (sahne, toplam)
    if os.name != "nt" and (os.cpu_count() or 1) > 1:
        import multiprocessing as mp
        with mp.get_context("fork").Pool(os.cpu_count()) as havuz:
            for b in havuz.imap(_kare_is, isler, chunksize=8):
                ff.stdin.write(b)
    else:
        for i in isler:
            ff.stdin.write(_kare_is(i))
    ff.stdin.close()
    ff.wait()
    print("bitti:", cikti)
    return sahne


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("secilen")
    ap.add_argument("cikti")
    ap.add_argument("--tarih", default=dt.date.today().isoformat())
    ap.add_argument("--font", default=".")
    ap.add_argument("--logo")
    ap.add_argument("--onizle", action="store_true")
    ap.add_argument("--arkaplan", help="kanca sahnesi icin gercek video (mp4) ya da kare klasoru")
    ap.add_argument("--aciklama", help="Instagram aciklamasini bu dosyaya yaz")
    a = ap.parse_args()
    FONT_DIR = a.font
    ARKAPLAN_DIR = a.arkaplan
    if ARKAPLAN_DIR and ARKAPLAN_DIR.lower().endswith(".mp4"):
        klasor = os.path.join(os.path.dirname(os.path.abspath(a.cikti)), "arkaplan_kareler")
        os.makedirs(klasor, exist_ok=True)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", ARKAPLAN_DIR, "-vf",
                        f"scale={W}:{H}:flags=lanczos,fps={FPS},eq=contrast=1.05:saturation=1.12", "-q:v", "3",
                        os.path.join(klasor, "%04d.jpg")], check=True)
        ARKAPLAN_DIR = klasor
    if a.aciklama:
        open(a.aciklama, "w", encoding="utf-8").write(aciklama_metni(json.load(open(a.secilen, encoding="utf-8")), dt.date.fromisoformat(a.tarih)) + "\n")
    veri = json.load(open(a.secilen, encoding="utf-8"))
    logo = Image.open(a.logo).convert("RGBA") if a.logo else None
    uret(sahneler(veri, dt.date.fromisoformat(a.tarih), logo), a.cikti, a.onizle)
