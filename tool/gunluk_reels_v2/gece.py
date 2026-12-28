# -*- coding: utf-8 -*-
"""Gece temali gunluk Reels (29.12.2026, kullanici onayladi; ~29 sn): kullanicinin 6 cizimi + gunun gunduz/gece mesafeleri.

Gece mesafesi uygulamanin kendi hesabidir (lib/kiyilama.dart: gun batimindan sonra buyuk balik). Panelde ayri secenek olur, otomatik paylasilmaz.
Cizimler: gece/sahne1-6.jpg, efektler: gece/*.m4a (kullanicinin videosundan). Hata verirse gunluk_reels.sh bu surumu atlar.

  python gece.py secilen.json cikti.mp4 --tarih 2026-12-29 --font DIR --logo logo.jpg [--aciklama a.txt] [--kapak k.jpg] [--onizle]
"""
import argparse, asyncio, datetime as dt, json, math, multiprocessing as mp, os, random, subprocess, sys, wave
from functools import lru_cache
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

B = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, B)
import aciklama_kelime, gunluk_v2 as g, motor  # noqa: E402
from senaryolar import KAV_DA, SORULAR, aralik, buyut, sayi, sec  # noqa: E402

W, H, FPS = 1080, 1920, 30
V, MAVI = (255, 206, 84), (150, 205, 255)
g.PALETLER["cizgi"] = dict(aile="koyu", vurgu=V)
K = 1.25  # calisma olcegi: 1080x1920'nin 1,25 kati, yakinlasinca netlik kalsin
SW, SH = int(W * K), int(H * K)

# lamba (941 genislikteki resimde), dalgalanan su bolgesi
LAMBA = {1: (180, 215), 2: (760, 190), 3: (105, 600), 4: (235, 105), 5: (180, 215)}
SU = {1: [[(700, 612), (941, 612), (941, 1470), (740, 1262), (400, 1140), (385, 830), (700, 780)]],
      3: [[(535, 1055), (941, 1055), (941, 1345), (735, 1345), (705, 1430), (550, 1400)]],
      5: [[(690, 705), (941, 705), (941, 1000), (860, 975), (690, 960)]],
      6: [[(760, 735), (941, 735), (941, 1150), (890, 1040), (825, 930)]]}


@lru_cache(maxsize=8)
def kaynak(n):
    im = Image.open(os.path.join(B, "gece", f"sahne{n}.jpg")).convert("RGB").resize((SW, SH), Image.LANCZOS)
    o = SW / 941
    m = Image.new("L", (SW, SH), 0)
    for p in SU.get(n, []):
        ImageDraw.Draw(m).polygon([(x * o, y * o) for x, y in p], fill=255)
    yy, xx = np.mgrid[0:SH:4, 0:SW:4]
    lx, ly = LAMBA.get(n, (0, -9999))
    isik = np.exp(-((xx - lx * o) ** 2 + (yy - ly * o) ** 2) / (2 * (190 * o) ** 2))
    isik = np.asarray(Image.fromarray((isik * 255).astype(np.uint8)).resize((SW, SH), Image.BILINEAR), np.float32)[..., None] / 255
    return np.asarray(im), np.asarray(m.filter(ImageFilter.GaussianBlur(14)), np.float32)[..., None] / 255, isik


def canli(n, t):
    """resmi hafifce canlandirir: su dalgalanir, lamba titrer; su alti sahnesi butunuyle salinir"""
    a, m, isik = kaynak(n)
    y = np.arange(SH)
    kay = lambda gen: np.rint(gen).astype(int)  # noqa: E731
    if n == 4:
        dx = kay(7 * np.sin(y / 150 + t * 1.7) + 3 * np.sin(y / 47 - t * 2.3))
        dy = kay(5 * np.sin(np.arange(SW) / 210 + t * 1.5))
        a = a[np.clip(y[:, None] + dy[None, :], 0, SH - 1), np.clip(np.arange(SW)[None, :] + dx[:, None], 0, SW - 1)]
    elif m.any():
        dx = kay(5 * np.sin(y / 11 + t * 4.2) + 3 * np.sin(y / 27 - t * 2.6))
        b = a[y[:, None], np.clip(np.arange(SW)[None, :] + dx[:, None], 0, SW - 1)]
        a = (a * (1 - m) + b * m)
    f = .10 * math.sin(t * 7) * math.sin(t * 3.1) + .06
    a = np.clip(a + isik * f * np.array([255, 170, 70], np.float32), 0, 255).astype(np.uint8)
    return Image.fromarray(a)


def kamera(n, t, sure, z0, z1, m0, m1, sars=0):
    u = motor.yumusak(t / sure)
    z, mx, my = z0 + (z1 - z0) * u, m0[0] + (m1[0] - m0[0]) * u, m0[1] + (m1[1] - m0[1]) * u
    if sars:
        g_ = math.exp(-t * 2.2) * sars + 2
        mx += g_ * math.sin(t * 47) / W; my += g_ * math.cos(t * 39) / H
    cw, ch = SW / z, SH / z
    x, y = min(max(mx * SW - cw / 2, 0), SW - cw), min(max(my * SH - ch / 2, 0), SH - ch)
    return canli(n, t).resize((W, H), Image.BICUBIC, box=(x, y, x + cw, y + ch)).convert("RGBA")


def zerre(img, t):
    kat = Image.new("RGBA", (W, H)); d = ImageDraw.Draw(kat); r = random.Random(5)
    for _ in range(45):
        x, y, b, h = r.randrange(W), r.randrange(H), r.choice([2, 3, 3, 5]), r.uniform(15, 60)
        y = 330 + (y - t * h) % (H - 330); x += 12 * math.sin(t + y / 90)
        d.ellipse([x - b, y - b, x + b, y + b], fill=(210, 255, 235, 110))
    img.alpha_composite(kat)


@lru_cache(maxsize=2)
def golge(ust):
    a = np.interp(np.arange(H), [0, 420, 640, 1230, 1400, H], [ust, ust * .7, 0, 0, 90, 60]).astype(np.uint8)
    k = Image.new("RGBA", (W, H), (4, 8, 22, 0)); k.putalpha(Image.fromarray(np.repeat(a[:, None], W, 1))); return k


CAM = {"kanca": (1, 1.02, 1.16, (.5, .5), (.42, .42), 0), "yem": (2, 1.0, 1.22, (.5, .5), (.55, .5), 0), "atis": (3, 1.28, 1.0, (.62, .30), (.5, .5), 0),
       "mera1": (4, 1.05, 1.12, (.5, .5), (.6, .5), 0), "mera2": (4, 1.12, 1.05, (.6, .5), (.45, .55), 0), "mera3": (4, 1.05, 1.12, (.45, .55), (.55, .5), 0),
       "suzdur": (4, 1.0, 1.55, (.5, .5), (.52, .56), 0), "geldi": (5, 1.12, 1.03, (.45, .5), (.5, .5), 26), "son": (6, 1.0, 1.05, (.5, .5), (.5, .55), 0)}

# her gun degisen metinler; kart: (sozcuk, ust, alt, alt satirin sozcugu)
KANCALAR = [
    dict(id="bir-atis", metin="Bir atışlık vaktin var mı? Hava kararınca, balık kıyıya yaklaşıyor!",
         kart=[(None, "BİR ATIŞLIK", "VAKTİN VAR MI?", None), ("Hava", "HAVA KARARINCA", "BALIK YAKLAŞIR", "kıyıya")],
         ac="Bir atışlık vaktin var mı? Hava kararınca balık kıyıya yaklaşıyor."),
    dict(id="gunduz-uzak", metin="Gündüz uzağa attın, balık yok. Gece aynı balık, kıyıya yaklaşıyor!",
         kart=[(None, "GÜNDÜZ UZAĞA ATTIN", "BALIK YOK", "balık"), ("Gece", "GECE BALIK", "KIYIYA YAKLAŞIR", "kıyıya")],
         ac="Gündüz uzağa attın, balık yok mu? Gece aynı balık kıyıya yaklaşıyor."),
    dict(id="toplama", metin="Güneş battı, oltayı toplama! Balık şimdi, kıyıya yaklaşıyor.",
         kart=[(None, "GÜNEŞ BATTI", "OLTAYI TOPLAMA!", "oltayı"), ("Balık", "BALIK ŞİMDİ", "KIYIYA YAKLAŞIYOR", "kıyıya")],
         ac="Güneş battı diye oltayı toplama. Balık şimdi kıyıya yaklaşıyor."),
]


def secim(tarih):
    return KANCALAR[sec(31, len(KANCALAR), tarih, sabit=True)], SORULAR[sec(32, len(SORULAR), tarih)]


def bul(metin, soz, sonra=0):
    i = g.anahtar(metin, soz, sonra)
    if not g._sade(metin.split()[i]).startswith(g._sade(soz)):
        raise ValueError(f"'{soz}' metinde yok: {metin}")
    return i


def yaz(img, m, y, b, renk=(255, 255, 255), t=1.0):
    g.yazi(img, m, W / 2, y, b, renk, t=t)


def yer_adi(mm):
    return mm["mera"] + (f", {mm['il']}" if mm.get("il") and mm["il"] not in mm["mera"] else "")


def sahneler(meralar, tarih, logo):
    S = []

    def ekle(ad, metin, ciz, ek=.05, en_az=0.0):
        S.append(dict(ad=ad, metin=metin, ciz=ciz, ek=ek, en_az=en_az))

    kn, sr = secim(tarih)
    (_, u1, a1, s1), (s2, u2, a2, s3) = kn["kart"]
    i1 = bul(kn["metin"], s1) if s1 else None
    i2 = bul(kn["metin"], s2, 1)
    i3 = bul(kn["metin"], s3, i2)

    def kanca(img, t, s):
        if t < s.an(i2) - .05:
            yaz(img, u1, 222, 112)
            yaz(img, a1, 340, 122, V, t=1 if i1 is None else (t - s.an(i1) + .1) * 5)
        else:
            yaz(img, u2, 222, 112, t=(t - s.an(i2) + .1) * 5)
            yaz(img, a2, 340, 122, V, t=(t - s.an(i3) + .1) * 5)
    ekle("kanca", kn["metin"], kanca)
    ekle("yem", "Yem tamam, yer tamam.", lambda *a: None)

    def atis(img, t, s):
        yaz(img, "BU GECE", 1120, 110, t=t * 4)
        yaz(img, "KAÇ METRE?", 1250, 150, V, t=(t - s.an(3) + .1) * 5)
    ekle("atis", "Peki bu gece kaç metre?", atis, ek=.35)

    for i, mm in enumerate(meralar):
        gn, bn = aralik(mm["gece"])[0], aralik(mm["buyuk"])[0]
        m = f"{['Bir', 'İki', 'Üç'][i]}: {mm['mera']}. Gece {sayi(gn)} metreden başlıyor."
        ie = len(m.split()) - 4

        def mera(img, t, s, mm=mm, i=i, ie=ie, bn=bn, gn=gn):
            d = ImageDraw.Draw(img)
            yaz(img, "BU GECE NEREYE ATMALI?", 250, 64)
            d.ellipse([90, 320, 190, 420], fill=V)
            d.text((140, 372), str(i + 1), font=g.font(80), fill=g.KOYU, anchor="mm")
            d.text((215, 372), buyut(yer_adi(mm)), font=g.font(44, "alt"), fill=(255, 255, 255), anchor="lm")
            yaz(img, buyut(mm["mera"]), 520, 150, t=t * 4)
            gece = t >= s.an(ie) - .05
            g.kesit(img, {**mm, "buyuk": mm["gece"] if gece else mm["buyuk"]}, (110, 690, W - 110, 1080),
                    t - (s.an(ie) if gece else s.an(1)) + (.7 if gece else .5), V if gece else MAVI)
            g.hap(img, f"GÜNDÜZ {bn} m", 330, 1215, 48, zemin=MAVI, t=(t - s.an(1) + .1) * 4)
            g.hap(img, f"GECE {gn} m", 750, 1215, 62, zemin=V, t=(t - s.an(ie) + .1) * 4)
        ekle(f"mera{i + 1}", m, mera)

    ekle("suzdur", "Yemi yavaş süzdür.", lambda *a: None, ek=.9)
    ekle("geldi", "Geldi!", lambda img, t, s: yaz(img, "GELDİ!", 1190, 230, V, t=t * 5 + .3), en_az=1.7)

    sert = max(x.get("dalga_m") or 0 for x in meralar) >= .8  # sert dalgada kaya uyarisi zorunlu
    u = "Dalga sertse, kayaya çıkma. " if sert else ""
    ms = f"{u}Kendi meranı {KAV_DA} ücretsiz gör. {sr['metin']}"
    n1, n2 = len(u.split()), len(ms.split()) - len(sr["metin"].split())
    q2, q3 = bul(ms, sr["a2"], n2), bul(ms, "Yorumlara", n2)

    def son(img, t, s):
        if sert and t < s.an(n1) - .05:
            yaz(img, "DALGA SERTSE", 225, 115)
            yaz(img, "KAYAYA ÇIKMA", 345, 122, V, t=(t - s.an(2) + .1) * 4)
        elif t < s.an(n2) - .05:
            yaz(img, "KENDİ MERANI GÖR", 235, 130, t=(t - s.an(n1) + .1) * 4)
            g.hap(img, "KIYIDANAV · ÜCRETSİZ", W / 2, 370, 54, zemin=V, t=(t - s.an(n1) - .3) * 3)
        else:
            yaz(img, sr["s1"], 225, 115, t=(t - s.an(n2) + .1) * 4)
            yaz(img, sr["s2"], 350, 135, V, t=(t - s.an(q2) + .1) * 4)
            g.hap(img, "YORUMLARA YAZ", W / 2, 1270, 54, zemin=(255, 255, 255), t=(t - s.an(q3)) * 3)
    ekle("son", ms, son, ek=.3)
    ekle("logo", "", lambda img, t, s: img.paste(g.logo_tam(logo)) if logo else None, en_az=1.0)
    return S


def kare(s, t, gt, top):
    if s.ad == "logo":
        img = Image.new("RGBA", (W, H)); s.ciz(img, t, s); return img.convert("RGB")
    n, z0, z1, a, b, sars = CAM[s.ad]
    img = kamera(n, t, s.sure, z0, z1, a, b, sars)
    if n == 4: zerre(img, gt)
    if s.ad.startswith("mera"): img.alpha_composite(Image.new("RGBA", (W, H), (2, 10, 24, 120)))
    elif s.ad not in ("yem", "suzdur"): img.alpha_composite(golge(130 if s.ad in ("kanca", "son") else 40))
    s.ciz(img, t, s)
    d = ImageDraw.Draw(img)
    d.text((W / 2, 130), g.HESAP, font=g.font(34, "alt"), fill=(255, 255, 255), anchor="mm")
    d.text((W - 40, 60), "Yapay zekâ ile üretildi", font=g.font(26, "alt"), fill=(255, 255, 255), stroke_width=2, stroke_fill=(0, 0, 0), anchor="rm")
    g.altyazi(img, s, t)
    if s.ad == "geldi" and t < .12: img = Image.blend(img, Image.new("RGBA", (W, H), (255, 255, 255, 255)), .5 * (1 - t / .12))
    ImageDraw.Draw(img).rectangle([0, 0, int(W * gt / top), 9], fill=V)
    return img.convert("RGB")


def kapak(meralar, yol):
    img = kamera(1, 0, 1, 1.02, 1.02, (.5, .5), (.5, .5)).convert("RGBA")
    a = np.interp(np.arange(H), [0, 900, 1150, 1550, H], [0, 0, 170, 190, 120]).astype(np.uint8)
    kat = Image.new("RGBA", (W, H), (4, 8, 22, 0))
    kat.putalpha(Image.fromarray(np.repeat(a[:, None], W, 1)))
    img.alpha_composite(kat)
    yaz(img, "BU GECE", 1130, 130)
    yaz(img, "BALIK KAÇ METREDE?", 1275, 170, V)
    f, ad = 50, " · ".join(buyut(m["mera"]) for m in meralar)
    while g.font(f, "kalin").getlength(ad) > 860 and f > 24:
        f -= 2
    g.hap(img, ad, W / 2, 1420, f, zemin=(255, 255, 255))
    ImageDraw.Draw(img).text((W - 40, 60), "Yapay zekâ ile üretildi", font=g.font(26, "alt"), fill=(255, 255, 255), stroke_width=2, stroke_fill=(0, 0, 0), anchor="rm")
    img.convert("RGB").save(yol, quality=92)


def aciklama_metni(meralar, tarih):
    kn, sr = secim(tarih)
    ay = ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran", "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"][tarih.month - 1]
    satir = [f"{['1️⃣', '2️⃣', '3️⃣'][i]} {yer_adi(m)}: büyük balık gündüz {aralik(m['buyuk'])[0]} m, gece {aralik(m['gece'])[0]} m'den başlıyor" for i, m in enumerate(meralar)]
    if max(x.get("dalga_m") or 0 for x in meralar) >= .8:
        satir += ["", "❌ Dalga sertse kayaya çıkma."]
    return "\n".join([f"🌙 Bu gece balık kaç metrede? Kıyıdan balık avı için gecenin meraları ({tarih.day} {ay})", "", kn["ac"], "",
                      aciklama_kelime.durum(meralar), *satir, "", *aciklama_kelime.bolum(meralar, tarih), "", sr["ac"], "", aciklama_kelime.etiketler(meralar)])


# ------------------------------------------------------------------ ses
def oku(yol):
    r = subprocess.run(["ffmpeg", "-v", "error", "-i", yol, "-f", "f32le", "-ac", "1", "-ar", "48000", "-"], stdout=subprocess.PIPE, check=True)
    return np.frombuffer(r.stdout, np.float32).copy()


def ses(L, klasor):
    """anlatim + efektler + hafif deniz ugultusu -> tum.wav"""
    n = int(sum(s.sure for s in L) * 48000)
    f = np.fft.rfftfreq(n, 1 / 48000)
    d = np.fft.irfft(np.fft.rfft(np.random.default_rng(3).normal(0, 1, n)) * np.where(f > 40, 1 / np.maximum(f, 40) ** .8, 0) * (f < 2500), n)
    mix = (d / np.abs(d).max() * (.05 + .03 * np.sin(np.arange(n) / 48000 * 1.1))).astype(np.float32)
    bas, t0 = {}, 0.0
    for s in L:
        bas[s.ad] = t0
        t0 += s.sure

    def koy(p, an, kazanc):
        i = int(an * 48000)
        p = p[:n - i]
        e = min(960, len(p) // 4)
        p[:e] *= np.linspace(0, 1, e)
        p[-e:] *= np.linspace(1, 0, e)
        mix[i:i + len(p)] += p * kazanc
    for s in L:
        if s.metin:
            koy(oku(os.path.join(klasor, s.ad + ".wav")), bas[s.ad], 1.0)
    for ad, an, kazanc in (("atis", bas["atis"] + .1, .55), ("su", bas["suzdur"] + .7, 1.0), ("makara", bas["geldi"] + .35, 1.0), ("zil", bas["logo"] - .3, 1.0)):
        koy(oku(os.path.join(B, "gece", ad + ".m4a")), an, kazanc)
    mix *= .95 / max(np.abs(mix).max(), .95)
    yol = os.path.join(klasor, "tum.wav")
    with wave.open(yol, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(48000)
        w.writeframes((mix * 32767).astype(np.int16).tobytes())
    return yol


# ------------------------------------------------------------------ uretim (isciler sahneleri kendileri kurar: Windows ve Linux'ta ayni)
_S = None


def kur(meralar, tarih, fontdir, logo, zaman):
    global _S
    g.FONT_DIR = fontdir
    L = []
    for d in sahneler(meralar, tarih, Image.open(logo).convert("RGBA") if logo else None):
        s = motor.Sahne(d)
        s.palet = "cizgi"
        s.__dict__.update((zaman or {}).get(s.ad, {}))
        L.append(s)
    _S = (L, sum(getattr(s, "sure", 0) for s in L))
    return L


def ciz(is_):
    i, n, gecen = is_
    L, top = _S
    s = L[i]
    fr = kare(s, n / FPS, gecen + n / FPS, top)
    if i and n < 5 and s.ad != "geldi":
        o = L[i - 1]
        fr = Image.blend(kare(o, o.sure - 1 / FPS, gecen, top), fr, (n + 1) / 6)
    return fr


def ciz_bayt(is_):
    return ciz(is_).tobytes()


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("secilen")
    ap.add_argument("cikti")
    ap.add_argument("--tarih", default=dt.date.today().isoformat())
    ap.add_argument("--font", default=".")
    ap.add_argument("--logo")
    ap.add_argument("--aciklama")
    ap.add_argument("--kapak")
    ap.add_argument("--onizle", action="store_true")
    a = ap.parse_args()
    meralar, tarih = json.load(open(a.secilen, encoding="utf-8"))["meralar"][:3], dt.date.fromisoformat(a.tarih)
    for m in meralar:
        if not 0 < aralik(m.get("gece"))[0] < aralik(m.get("buyuk"))[0]:
            sys.exit(f"{m['mera']}: gece mesafesi gündüzden yakın değil ({m.get('gece')} / {m.get('buyuk')}); gece videosu üretilmedi")
    L = kur(meralar, tarih, a.font, a.logo, None)
    print("gece senaryosu:", "kanca=%s soru=%s" % tuple(x["id"] for x in secim(tarih)))
    if a.aciklama:
        open(a.aciklama, "w", encoding="utf-8").write(aciklama_metni(meralar, tarih) + "\n")
    if a.kapak:
        kapak(meralar, a.kapak)
    klasor = os.path.join(os.path.dirname(os.path.abspath(a.cikti)), "gece_ses")
    os.makedirs(klasor, exist_ok=True)

    async def hepsi():
        for s in L:
            await motor.seslendir(s, klasor)
    asyncio.run(hepsi())
    zaman = {s.ad: dict(sure=round(s.sure * FPS) / FPS, kelimeler=s.kelimeler, obekler=s.obekler) for s in L}
    L = kur(meralar, tarih, a.font, a.logo, zaman)
    print("sureler:", " ".join(f"{s.ad}={s.sure:.1f}" for s in L), f"| toplam {_S[1]:.1f} sn")
    isler, gecen = [], 0.0
    for i, s in enumerate(L):
        isler += [(i, n, gecen) for n in range(round(s.sure * FPS))]
        gecen += s.sure
    if a.onizle:
        T, j = Image.new("RGB", (330 * 7, 587 * 2)), 0
        for i, s in enumerate(L):
            for u in ((.3, .9) if s.ad in ("kanca", "mera1", "son") else (.8,)):
                n = [x for x in isler if x[0] == i][int(u * s.sure * FPS)]
                T.paste(ciz(n).resize((330, 587), Image.LANCZOS), (j % 7 * 330, j // 7 * 587))
                j += 1
        T.save(os.path.join(os.path.dirname(os.path.abspath(a.cikti)), "gece_onizleme.jpg"), quality=88)
        sys.exit()
    tum = ses(L, klasor)
    ff = subprocess.Popen(
        ["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-", "-i", tum,
         "-af", "loudnorm=I=-14:TP=-1.5:LRA=7", "-c:v", "libx264", "-profile:v", "high", "-crf", "20", "-pix_fmt", "yuv420p",
         "-c:a", "aac", "-b:a", "160k", "-ar", "48000", "-ac", "2", "-movflags", "+faststart", a.cikti], stdin=subprocess.PIPE)
    with mp.Pool(max(1, min(6, os.cpu_count() or 1)), kur, (meralar, tarih, a.font, a.logo, zaman)) as havuz:
        for b in havuz.imap(ciz_bayt, isler, chunksize=8):
            ff.stdin.write(b)
    ff.stdin.close()
    if ff.wait():
        sys.exit("ffmpeg hatası")
    print("bitti:", a.cikti)
