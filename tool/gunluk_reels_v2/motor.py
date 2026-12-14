# -*- coding: utf-8 -*-
"""KiyidanAv Reels format motoru (bkz. ../dugum_videosu/VIDEO_FORMATI.md).
Ahmet sesi, kelime kelime altyazi, su alti zemini, muzik yok.

Sahne: dict(ad, metin, ciz, ek=0.0, en_az=0.0)
  metin: "kelime kelime"; ekranda farkli yazilacaksa  EKRAN|soylenen  (soylenen icindeki bosluk: _ )
  ciz(img, t, s): t = sahne ici saniye, s.sure, s.an(i) = i. ekran kelimesinin baslama ani
"""
import asyncio, math, os, random, subprocess, sys, wave
from functools import lru_cache
import numpy as np
from PIL import Image, ImageDraw, ImageFont
import edge_tts

W, H, FPS = 1080, 1920, 30
SES_ADI, HIZ = "tr-TR-AhmetNeural", "+26%"
SARI, BEYAZ, GRI = (255, 202, 40), (255, 255, 255), (128, 146, 168)
YESIL, KIRMIZI, KOYU = (46, 199, 112), (236, 72, 62), (6, 18, 34)
HESAP = "@kiyidanav"


def yumusak(t):
    t = min(max(t, 0.0), 1.0)
    return t * t * (3 - 2 * t)


def ara(a, b, t):
    return a + (b - a) * t


@lru_cache(maxsize=None)
def font(boy, tur="baslik"):
    ad = {"baslik": "impact.ttf", "alt": "ariblk.ttf", "ince": "arialbd.ttf"}[tur]
    return ImageFont.truetype("C:/Windows/Fonts/" + ad, boy)


# ------------------------------------------------------------ cizim parcalari
def yazi(img, metin, x, y, boy, renk=BEYAZ, t=1.0, tur="baslik", golge=True):
    if t <= 0:
        return
    u = min(t, 1.0) - 1
    olcek = 1 + 2.2 * u ** 3 + 1.2 * u ** 2
    f = font(boy, tur)
    k = f.getbbox(metin)
    kat = Image.new("RGBA", (k[2] - k[0] + 24, k[3] - k[1] + 24))
    d = ImageDraw.Draw(kat)
    if golge:
        d.text((15 - k[0], 17 - k[1]), metin, font=f, fill=(0, 0, 0, 150))
    d.text((10 - k[0], 10 - k[1]), metin, font=f, fill=renk)
    if abs(olcek - 1) > .002:
        kat = kat.resize((max(int(kat.width * olcek), 1), max(int(kat.height * olcek), 1)), Image.LANCZOS)
    img.paste(kat, (int(x - kat.width / 2), int(y - kat.height / 2)), kat)


def hap(img, metin, x, y, boy=40, zemin=SARI, renk=KOYU, t=1.0, tur="alt"):
    if t <= 0:
        return
    f = font(boy, tur)
    g = f.getlength(metin) + boy * 1.5
    yuk = boy * 1.9 * yumusak(t * 2)
    if yuk < 6:
        return
    ImageDraw.Draw(img).rounded_rectangle([x - g / 2, y - yuk / 2, x + g / 2, y + yuk / 2], yuk / 2, fill=zemin)
    if t > .3:
        ImageDraw.Draw(img).text((x, y), metin, font=f, fill=renk, anchor="mm")


def isaret(img, x, y, dogru, t, r=58):
    if t <= 0:
        return
    r = r * (1 + .25 * math.sin(min(t, 1) * math.pi))
    r *= yumusak(t * 2)
    d = ImageDraw.Draw(img)
    d.ellipse([x - r, y - r, x + r, y + r], fill=YESIL if dogru else KIRMIZI)
    w = max(int(r * .2), 2)
    if dogru:
        d.line([(x - r * .45, y), (x - r * .1, y + r * .35), (x + r * .48, y - r * .32)], fill=BEYAZ, width=w, joint="curve")
    else:
        for a in (1, -1):
            d.line([(x - r * .35, y - a * r * .35), (x + r * .35, y + a * r * .35)], fill=BEYAZ, width=w)


def balik(img, x, y, boy=170, yon=1, renk=(4, 14, 26), t=0.0):
    """yon=1: basi sola bakar... balik silueti; yon=-1 basi saga."""
    d = ImageDraw.Draw(img)
    kuyruk = math.sin(t * 9 + x / 60) * boy * .06

    def p(px, py):
        return (x + yon * px * boy, y + py * boy)
    govde = [p(-.5, 0), p(-.36, -.14), p(-.1, -.2), p(.18, -.14), p(.32, -.04), p(.32, .04),
             p(.16, .14), p(-.12, .18), p(-.36, .11)]
    d.polygon(govde, fill=renk)
    d.polygon([p(.28, 0), (x + yon * .52 * boy, y - .16 * boy + kuyruk),
               (x + yon * .46 * boy, y + kuyruk), (x + yon * .52 * boy, y + .16 * boy + kuyruk)], fill=renk)
    d.polygon([p(-.12, -.17), p(.06, -.29), p(.14, -.13)], fill=renk)
    gx, gy = p(-.34, -.04)
    d.ellipse([gx - boy * .022, gy - boy * .022, gx + boy * .022, gy + boy * .022], fill=(200, 215, 230))


@lru_cache(maxsize=1)
def zemin_sabit():
    y = np.linspace(0, 1, H)
    renkler = np.array([(9, 36, 66), (13, 62, 100), (7, 36, 66), (3, 14, 28)])
    g = np.stack([np.interp(y, [0, .35, .68, 1], renkler[:, i]) for i in range(3)], 1)
    return Image.fromarray(np.repeat(g[:, None, :], W, 1).astype(np.uint8), "RGB").convert("RGBA")


def zemin(t):
    img = zemin_sabit().copy()
    kat = Image.new("RGBA", (W // 4, H // 4))
    d = ImageDraw.Draw(kat)
    for i, (x0, g) in enumerate([(30, 16), (90, 9), (150, 22), (215, 11)]):
        x = x0 + 10 * math.sin(t * .5 + i * 1.7)
        d.polygon([(x, 0), (x + g, 0), (x + g - 70, 480), (x - 115, 480)], fill=(140, 200, 240, 16))
    img.alpha_composite(kat.resize((W, H), Image.BILINEAR))
    d = ImageDraw.Draw(img)
    r_ = random.Random(7)
    for _ in range(26):
        x, y0, r, hiz = r_.randrange(W), r_.randrange(H), r_.choice([3, 4, 6, 8]), r_.uniform(30, 90)
        y = (y0 - t * hiz) % H
        d.ellipse([x - r, y - r, x + r, y + r], outline=(92, 140, 184), width=2)
    return img


# ------------------------------------------------------------ altyazi
def altyazi(img, s, t):
    obek = None
    for o in s.obekler:
        if t >= o[0][1] - .08:
            obek = o
    if obek is None:
        return
    f = font(48, "alt")
    satirlar, satir, g = [], [], 0
    for k in obek:
        gen = f.getlength(k[0] + " ")
        if satir and g + gen > 830:
            satirlar.append(satir)
            satir, g = [], 0
        satir.append(k)
        g += gen
    satirlar.append(satir)
    yuk = 70
    en = max(f.getlength(" ".join(k[0] for k in sa)) for sa in satirlar)
    ust = 1390 - len(satirlar) * yuk / 2
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([W / 2 - en / 2 - 34, ust - 18, W / 2 + en / 2 + 34, ust + len(satirlar) * yuk + 12],
                        28, fill=(3, 11, 24))
    for i, sa in enumerate(satirlar):
        x = W / 2 - f.getlength(" ".join(k[0] for k in sa)) / 2
        for ekran, bas, bit in sa:
            renk = GRI if t < bas - .02 else (SARI if t < bit else BEYAZ)
            d.text((x, ust + i * yuk + yuk / 2), ekran, font=f, fill=renk, anchor="lm")
            x += f.getlength(ekran + " ")


# ------------------------------------------------------------ ses
class Sahne:
    def __init__(self, tanim):
        self.__dict__.update(tanim)
        self.ek = tanim.get("ek", 0.0)
        self.en_az = tanim.get("en_az", 0.0)
        self.kelimeler = []  # (ekran, bas, bit)
        self.obekler = []

    def an(self, i):
        if not self.kelimeler:
            return 0.0
        return self.kelimeler[min(i, len(self.kelimeler) - 1)][1]


async def seslendir(s, klasor):
    s.sure = s.en_az
    if not s.metin:
        return None
    parcalar = [p.split("|") if "|" in p else [p, p] for p in s.metin.split()]
    soylenen = " ".join(p[1].replace("_", " ") for p in parcalar)
    mp3, wav = os.path.join(klasor, s.ad + ".mp3"), os.path.join(klasor, s.ad + ".wav")
    olaylar = []
    with open(mp3, "wb") as f:
        async for c in edge_tts.Communicate(soylenen, SES_ADI, rate=HIZ, boundary="WordBoundary").stream():
            if c["type"] == "audio":
                f.write(c["data"])
            elif c["type"] == "WordBoundary":
                olaylar.append((c["offset"] / 1e7, (c["offset"] + c["duration"]) / 1e7))
    adet = [len(p[1].split("_")) for p in parcalar]
    if sum(adet) != len(olaylar):
        print(f"UYARI {s.ad}: beklenen {sum(adet)} kelime, gelen {len(olaylar)} (zamanlar harf sayisina gore dagitildi)")
        bas, bit = olaylar[0][0], olaylar[-1][1]
        harf = np.cumsum([0] + [len(p[1]) for p in parcalar]) / sum(len(p[1]) for p in parcalar)
        zaman = [(bas + (bit - bas) * harf[i], bas + (bit - bas) * harf[i + 1]) for i in range(len(parcalar))]
    else:
        zaman, i = [], 0
        for n in adet:
            zaman.append((olaylar[i][0], olaylar[i + n - 1][1]))
            i += n
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", mp3, "-ar", "48000", "-ac", "1", wav], check=True)
    # uzun duraklamalari kirp (referans temposu) ve kelime zamanlarini kaydir
    with wave.open(wav) as f:
        x = np.frombuffer(f.readframes(f.getnframes()), np.int16)
    parca, son, kayma, yeni = [], 0, 0.0, []
    for i, (a, b) in enumerate(zaman):
        if i and a - zaman[i - 1][1] > .32:
            k0, k1 = zaman[i - 1][1] + .18, a - .12
            if k1 > k0:
                parca.append(x[son:int(k0 * 48000)])
                son = int(k1 * 48000)
                kayma += k1 - k0
        yeni.append((a - kayma, b - kayma))
    parca.append(x[son:])
    zaman = yeni
    with wave.open(wav, "wb") as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(48000)
        f.writeframes(np.concatenate(parca).tobytes())
    # edge-tts kelime baslangiclarini erken bildiriyor: gercek ses baslangicina kaydir
    y = np.abs(np.concatenate(parca).astype(np.int32))
    var = y[:len(y) // 480 * 480].reshape(-1, 480).max(1) > 600
    for i, (a_, b_) in enumerate(zaman):
        j = int(a_ * 100)
        sesli = np.where(var[j:int(b_ * 100)])[0]
        if len(sesli):
            zaman[i] = ((j + sesli[0]) / 100 if sesli[0] else a_, b_)
    s.kelimeler = [(p[0].replace("_", " "), a, b) for p, (a, b) in zip(parcalar, zaman)]
    obek = []
    for k in s.kelimeler:
        obek.append(k)
        if k[0][-1] in ".?!:" or len(obek) >= 5 or (k[0][-1] == "," and len(obek) >= 3):
            s.obekler.append(obek)
            obek = []
    if obek:
        s.obekler.append(obek)
    s.sure = max(s.en_az, s.kelimeler[-1][2] + .25 + s.ek)
    return wav


def kare(s, t, genel_t, toplam):
    img = zemin(genel_t)
    s.ciz(img, t, s)
    yazi(img, HESAP, W / 2, 130, 30, (150, 182, 212), tur="alt", golge=False)
    altyazi(img, s, t)
    ImageDraw.Draw(img).rectangle([0, 0, int(W * genel_t / toplam), 9], fill=SARI)
    return img.convert("RGB")


def uret(tanimlar, cikti):
    klasor = os.path.join(os.path.dirname(cikti), "ses")
    os.makedirs(klasor, exist_ok=True)
    sahneler = [Sahne(d) for d in tanimlar]

    async def hepsi():
        return [await seslendir(s, klasor) for s in sahneler]
    wavlar = asyncio.run(hepsi())
    for s in sahneler:
        s.sure = round(s.sure * FPS) / FPS
    toplam = sum(s.sure for s in sahneler)
    print("sureler:", " ".join(f"{s.ad}={s.sure:.1f}" for s in sahneler), f"| toplam {toplam:.1f} sn")

    if "--onizle" in sys.argv:
        sayfa = Image.new("RGB", (360 * 6, 640 * math.ceil(len(sahneler) * 2 / 6)))
        n = 0
        for i, s in enumerate(sahneler):
            for t in (0.0 if i == 0 else s.sure * .5, s.sure - .1):
                sayfa.paste(kare(s, t, 1, toplam).resize((360, 640), Image.LANCZOS), (n % 6 * 360, n // 6 * 640))
                n += 1
        sayfa.save(os.path.join(os.path.dirname(cikti), "onizleme.jpg"), quality=90)
        return

    parcalar = []
    for s, w in zip(sahneler, wavlar):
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
         "-i", "-", "-i", tum, "-af", "loudnorm=I=-14:TP=-1.5:LRA=7", "-c:v", "libx264", "-crf", "19",
         "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "160k", "-ar", "48000", "-ac", "2",
         "-movflags", "+faststart", cikti], stdin=subprocess.PIPE)
    gecen = 0.0
    for s in sahneler:
        for n in range(round(s.sure * FPS)):
            ff.stdin.write(kare(s, n / FPS, gecen + n / FPS, toplam).tobytes())
        gecen += s.sure
    ff.stdin.close()
    ff.wait()
    print("bitti:", cikti)
