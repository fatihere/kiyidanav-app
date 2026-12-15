# -*- coding: utf-8 -*-
"""Kampanya Stüdyosu "Anlatımlı Reels" (Instagram deneme video formatı, 15.12.2026).
Kampanya verisinden senaryoyu kendisi kurar: kanca, teşhis, söz, Bir/İki/Üç adımları, fiyat, soru, kaydet, sonraki konu, logo.
Ses: Ahmet (edge-tts, ../gunluk_reels_v2/motor.py), kelime kelime altyazı, Boğaz manzarası, müzik yok.

  python kampanya_reels.py is.json cikti.mp4 [--onizle] [--aciklama aciklama.txt]
is.json: {"campaign_id", "ad", "eski", "yeni", "yuzde", "rod_specs": [], "reel_specs": [],
          "urunler": [{"ad", "marka", "kind", "gorsel" (is.json'a göre yol)}]}
"""
import argparse, asyncio, json, math, os, re, subprocess, sys, wave
from functools import lru_cache
import numpy as np
from PIL import Image, ImageDraw, ImageFont

KOK = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, KOK)
sys.path.insert(0, os.path.join(KOK, "..", "gunluk_reels_v2"))
import motor  # noqa: E402  (seslendirme, kelime zamanları, altyazı)
from bogaz import arka_plan  # noqa: E402

W, H, FPS = 1080, 1920, 30
SARI, BEYAZ, YESIL, KIRMIZI, KOYU = motor.SARI, motor.BEYAZ, motor.YESIL, motor.KIRMIZI, motor.KOYU
yumusak, ara, isaret = motor.yumusak, motor.ara, motor.isaret
LACI = (28, 52, 84)
EN_UZUN = 59.0

# ------------------------------------------------------------------ yazı tipleri
# Onaylanan örnek Impact / Arial Black / Arial Bold ile çizildi. Linux'ta ttf-mscorefonts-installer aynılarını kurar;
# yoksa en yakın açık yazı tipleri (Anton, Archivo Black, Liberation Sans Bold) kullanılır.
FONT_DIR = os.environ.get("KAMPANYA_REELS_FONT", "")
ADAYLAR = {
    "baslik": ["impact.ttf", "Impact.ttf", "Anton-Regular.ttf"],
    "alt": ["ariblk.ttf", "Arial_Black.ttf", "ArchivoBlack-Regular.ttf"],
    "ince": ["arialbd.ttf", "Arial_Bold.ttf", "LiberationSans-Bold.ttf"],
}
KLASORLER = ["C:/Windows/Fonts", "/usr/share/fonts/truetype/msttcorefonts", "/usr/share/fonts/truetype/liberation",
             "/usr/share/fonts/truetype/liberation2"]


@lru_cache(maxsize=None)
def font_yolu(tur):
    for ad in ADAYLAR[tur]:
        for k in ([FONT_DIR] if FONT_DIR else []) + KLASORLER:
            p = os.path.join(k, ad)
            if os.path.isfile(p):
                return p
    raise SystemExit(f"yazı tipi bulunamadı: {tur} ({', '.join(ADAYLAR[tur])})")


@lru_cache(maxsize=None)
def font(boy, tur="baslik"):
    return ImageFont.truetype(font_yolu(tur), int(boy))


motor.font = font  # motor.altyazi / hap da aynı yazı tiplerini kullansın
hap = motor.hap


def yazi(img, metin, x, y, boy, renk=BEYAZ, t=1.0, tur="baslik", en_fazla=1000):
    """büyük yazı + koyu kontur (açık gökyüzünde okunsun); sığmazsa küçülür"""
    if t <= 0 or not metin:
        return
    f = font(boy, tur)
    while boy > 30 and f.getlength(metin) > en_fazla:
        boy -= 4
        f = font(boy, tur)
    u = min(t, 1.0) - 1
    olcek = 1 + 2.2 * u ** 3 + 1.2 * u ** 2
    c = max(int(boy * .055), 3)
    k = f.getbbox(metin, stroke_width=c)
    kat = Image.new("RGBA", (k[2] - k[0] + 24, k[3] - k[1] + 24))
    d = ImageDraw.Draw(kat)
    d.text((16 - k[0], 18 - k[1]), metin, font=f, fill=(0, 0, 0, 110), stroke_width=c, stroke_fill=(0, 0, 0, 110))
    d.text((10 - k[0], 10 - k[1]), metin, font=f, fill=renk, stroke_width=c, stroke_fill=(8, 24, 46))
    if abs(olcek - 1) > .002:
        kat = kat.resize((max(int(kat.width * olcek), 1), max(int(kat.height * olcek), 1)), Image.LANCZOS)
    img.paste(kat, (int(x - kat.width / 2), int(y - kat.height / 2)), kat)


def kare(s, t, genel_t, toplam):
    img = arka_plan(genel_t, getattr(s, "su", None), getattr(s, "ufuk", 700))
    s.ciz(img, t, s)
    yazi(img, motor.HESAP, W / 2, 130, 30, (235, 243, 252), tur="alt")
    motor.altyazi(img, s, t)
    ImageDraw.Draw(img).rectangle([0, 0, int(W * genel_t / toplam), 9], fill=SARI)
    return img.convert("RGB")


# ------------------------------------------------------------------ Türkçe okunuş
BIRLER = ["", "bir", "iki", "üç", "dört", "beş", "altı", "yedi", "sekiz", "dokuz"]
ONLAR = ["", "on", "yirmi", "otuz", "kırk", "elli", "altmış", "yetmiş", "seksen", "doksan"]
HARF = {"a": "a", "b": "be", "c": "ce", "ç": "çe", "d": "de", "e": "e", "f": "fe", "g": "ge", "ğ": "yumuşak ge", "h": "he",
        "ı": "ı", "i": "i", "j": "je", "k": "ka", "l": "le", "m": "me", "n": "ne", "o": "o", "ö": "ö", "p": "pe", "q": "kü",
        "r": "re", "s": "se", "ş": "şe", "t": "te", "u": "u", "ü": "ü", "v": "ve", "w": "çift ve", "x": "iks", "y": "ye", "z": "ze"}


def sayi_oku(n):
    n = int(n)
    if n == 0:
        return "sıfır"
    parca = []
    for bolen, ad in ((10 ** 9, "milyar"), (10 ** 6, "milyon"), (1000, "bin")):
        if n >= bolen:
            k, n = divmod(n, bolen)
            parca.append(ad if (bolen == 1000 and k == 1) else sayi_oku(k) + " " + ad)
    if n >= 100:
        k, n = divmod(n, 100)
        parca.append(("" if k == 1 else BIRLER[k] + " ") + "yüz")
    if n >= 10:
        parca.append(ONLAR[n // 10])
        n %= 10
    if n:
        parca.append(BIRLER[n])
    return " ".join(parca)


def tr_kucuk(s):
    return s.replace("I", "ı").replace("İ", "i").lower()


def tr_buyuk(s):
    return s.replace("i", "İ").replace("ı", "I").upper()


@lru_cache(maxsize=1)
def sozluk():
    p = os.path.join(KOK, "okunus.json")
    return {tr_kucuk(k): v for k, v in json.load(open(p, encoding="utf-8")).items()} if os.path.isfile(p) else {}


BIRIM = {"cm": "santim", "mm": "milim", "m": "metre", "mt": "metre", "metre": "metre", "gr": "gram", "g": "gram",
         "kg": "kilo", "lb": "libre", "mah": "miliamper", "w": "vat", "v": "volt", "lt": "litre", "l": "litre"}


def parca_oku(p):
    """tek kelimenin okunuşu (boşluklu); None: olduğu gibi okunur"""
    ana = p.strip(".,;:!?()\"'")
    if not ana:
        return None
    s = sozluk().get(tr_kucuk(ana))
    if s:
        return s
    if not re.search(r"\d", ana) and not re.search(r"[-&/+]", ana):
        return None
    m = re.fullmatch(r"(\d+(?:[.,]\d+)?)(?:-(\d+(?:[.,]\d+)?))?\s*([a-zA-ZçğıöşüÇĞİÖŞÜ]*)", ana)
    if m and (not m.group(3) or tr_kucuk(m.group(3)) in BIRIM):
        def oku(x):
            if "," in x or ("." in x and len(x.split(".")[-1]) != 3):
                a, b = re.split(r"[.,]", x, 1)
                return sayi_oku(a) + " virgül " + sayi_oku(b)
            return sayi_oku(x.replace(".", ""))
        metin = oku(m.group(1)) + (" " + oku(m.group(2)) if m.group(2) else "")
        if m.group(3):
            metin += " " + BIRIM[tr_kucuk(m.group(3))]
        return metin
    # kod / marka: harf grupları olduğu gibi, rakamlar sayı olarak, tek harfler harf adıyla
    sonuc = []
    for g in re.findall(r"\d+|[A-Za-zÇĞİÖŞÜçğıöşü]+|&", ana):
        if g == "&":
            sonuc.append("ve")
        elif g.isdigit():
            sonuc.append(sayi_oku(g))
        elif len(g) == 1:
            sonuc.append(HARF.get(tr_kucuk(g), g))
        else:
            sonuc.append(sozluk().get(tr_kucuk(g), g))
    return " ".join(sonuc) if sonuc else None


def okut(metin):
    """ekran metni → motor biçimi (EKRAN|söylenen_kelimeler)"""
    out = []
    for p in metin.split():
        o = parca_oku(p)
        if o is None:
            out.append(p)
        else:
            son = re.search(r"[.,;:!?]+$", p)
            o = o.strip() + (son.group(0) if son else "")
            out.append(p + "|" + o.replace(" ", "_"))
    return " ".join(out)


def para(x):
    x = float(x)
    if abs(x - round(x)) < .005:
        return f"{int(round(x)):,}".replace(",", ".") + " TL"
    return f"{x:,.2f}".replace(",", "X").replace(".", ",").replace("X", ".") + " TL"


def para_soyle(x):
    n = int(round(float(x)))
    return f"{n:,}".replace(",", ".") + "|" + sayi_oku(n).replace(" ", "_")


# ------------------------------------------------------------------ ürünler
GENEL = {"olta", "kamışı", "kamış", "kamisi", "makarası", "makara", "makinesi", "makine", "misina", "misinası", "ip", "ipi",
         "spin", "surf", "lrf", "klipsli", "fırdöndü", "fırdöndüsü", "-", "&", "ve", "set", "seti", "takım", "takımı", "kampanya", "dark", "green", "olta"}


def tur_bul(u):
    k, ad = (u.get("kind") or "").lower(), tr_kucuk(u.get("ad", ""))
    if k in ("rod", "reel"):
        return k
    if re.search(r"kamış|kamis", ad):
        return "rod"
    if re.search(r"makara|makine", ad):
        return "reel"
    if re.search(r"misina|\bip\b|örgü|floro|fluoro|\bpe\b|x4|x8", ad):
        return "line"
    return "other"


def kisa_ad(ad, marka):
    p = ad.split()
    bas = 0
    if marka:
        for i, x in enumerate(p):
            if tr_kucuk(x).startswith(tr_kucuk(marka.split()[0])):
                bas = i
                break
    sec = [p[bas]] if p else []
    for j, x in enumerate(p[bas + 1:]):
        if j == 0 and re.fullmatch(r"[A-Za-z]{1,4}-?\d{2,5}[A-Za-z]?", x):
            sec.append(x)          # model kodu (HM-3001): ekranda kalır, okunmaz
            continue
        if re.search(r"\d", x) or tr_kucuk(x.strip(",.")) in GENEL or len(sec) >= 3:
            break
        sec.append(x.strip(",."))
    return " ".join(sec) or ad[:24]


def cins(u):
    """ürün cinsi (okunacak, küçük harf): örgü ip, florokarbon misina, klipsli fırdöndü..."""
    ad = tr_kucuk(u["ad"])
    if re.search(r"floro|fluoro", ad):
        return "florokarbon misina"
    if re.search(r"örgü|\bpe\b|x4|x8|x9|x12", ad):
        return "örgü ip"
    if "misina" in ad:
        return "misina"
    if re.search(r"fırdöndü|firdondu|swivel", ad):
        return ("klipsli " if "klips" in ad else "") + "fırdöndü"
    for k in ("iğne", "jig", "kaşık", "rapala", "suni yem", "kurşun", "şamandıra", "çanta", "kutu", "kafa feneri", "makas", "pense"):
        if k in ad:
            return k
    return ""


def uzunluk(u):
    m = re.search(r"(\d+)\s*(m|mt|metre)\b", tr_kucuk(u["ad"]))
    return m.group(1) if m else ""


def spec(liste, *anahtar):
    """anahtarlar öncelik sırasıyla aranır ("uzunluk" varsa "kapalı boy" seçilmez)"""
    for k in anahtar:
        for s in liste or []:
            a, _, d = str(s).partition(":")
            if k in tr_kucuk(a) and "kapalı" not in tr_kucuk(a) and d.strip():
                return d.strip()
    return ""


def hazirla(veri, kok):
    U = []
    for i, u in enumerate(veri["urunler"]):
        u = dict(u)
        u["tur"] = tur_bul(u)
        u["kisa"] = kisa_ad(u["ad"], u.get("marka", ""))
        u["foto"] = os.path.join(kok, u["gorsel"]) if u.get("gorsel") else ""
        u["no"] = i
        U.append(u)
    rod = next((u for u in U if u["tur"] == "rod"), None)
    reel = next((u for u in U if u["tur"] == "reel"), None)
    boy = spec(veri.get("rod_specs"), "uzunluk", "boy")
    atis = spec(veri.get("rod_specs"), "atış", "atis", "gram")
    govde = spec(veri.get("reel_specs"), "gövde", "govde", "boy")
    if rod:
        rod["etiketler"] = [x for x in (tr_buyuk(boy.replace(" ", " ")) if boy else "", tr_buyuk(atis) if atis else "") if x]
        rod["alt"] = " · ".join(rod["etiketler"]) or "OLTA KAMIŞI"
    if reel:
        reel["etiketler"] = [tr_buyuk(govde) + " GÖVDE"] if govde else []
        reel["alt"] = (reel["etiketler"][0] + " · " if govde else "") + "OLTA MAKİNESİ"
    for u in U:
        if "alt" not in u:
            c, m = cins(u), uzunluk(u)
            u["alt"] = tr_buyuk(" ".join(x for x in ((m + " M") if m else "", c) if x)) or tr_buyuk(u.get("marka", ""))
            u["etiketler"] = []
    return U, rod, reel, boy, atis, govde


# ------------------------------------------------------------------ çizim parçaları
@lru_cache(maxsize=None)
def foto(yol, en, boy):
    if not yol or not os.path.isfile(yol):
        im = Image.new("RGBA", (10, 10))
    else:
        im = Image.open(yol).convert("RGBA")
        b = im.getbbox()
        if b:
            im = im.crop(b)
    k = min(en / im.width, boy / im.height)
    return im.resize((max(int(im.width * k), 1), max(int(im.height * k), 1)), Image.LANCZOS)


def kart(img, u, cx, cy, en, boy, g=1.0, adli=True):
    """beyaz yuvarlak kart + gerçek ürün fotoğrafı + ad"""
    if g <= 0:
        return
    d = ImageDraw.Draw(img)
    e, b = en * (.85 + .15 * g), boy * (.85 + .15 * g)
    golge = Image.new("RGBA", img.size)
    ImageDraw.Draw(golge).rounded_rectangle([cx - e / 2 + 10, cy - b / 2 + 16, cx + e / 2 + 10, cy + b / 2 + 16], 40, fill=(0, 0, 0, int(90 * g)))
    img.alpha_composite(golge)
    d.rounded_rectangle([cx - e / 2, cy - b / 2, cx + e / 2, cy + b / 2], 40, fill=(250, 252, 255), outline=SARI, width=6)
    alt = 110 if adli else 30
    im = foto(u["foto"], int(e - 60), int(b - alt - 40))
    img.alpha_composite(im, (int(cx - im.width / 2), int(cy - b / 2 + 25 + (b - alt - 40 - im.height) / 2)))
    if adli:
        for metin, y, boy_, tur, renk in ((tr_buyuk(u["kisa"]), cy + b / 2 - 78, min(52, e / 9), "baslik", KOYU),
                                          (u["alt"], cy + b / 2 - 32, min(30, e / 15), "ince", (60, 80, 110))):
            f = font(boy_, tur)
            while boy_ > 16 and f.getlength(metin) > e - 40:
                boy_ -= 2
                f = font(boy_, tur)
            d.text((cx, y), metin, font=f, fill=renk, anchor="mm")


def baslik_adim(img, t, no, ad, adet):
    d = ImageDraw.Draw(img)
    for i in range(adet):
        x = 540 + (i - (adet - 1) / 2) * 150
        d.rounded_rectangle([x - 62, 205, x + 62, 217], 6, fill=SARI if i < no else (70, 100, 134))
    r = 56 * yumusak(t / .3)
    d.ellipse([130 - r, 315 - r, 130 + r, 315 + r], fill=SARI)
    if r > 40:
        d.text((130, 315), str(no), font=font(64), fill=KOYU, anchor="mm")
    yazi(img, ad, 600, 317, 96, SARI, (t - .1) / .35, en_fazla=780)


def an(s, desen, yedek=0):
    """sahnede 'desen' ile başlayan ilk ekran kelimesinin başlama anı"""
    for k in s.kelimeler:
        if tr_kucuk(k[0]).strip(".,:;!?").startswith(desen):
            return k[1]
    return s.an(yedek)


def yerlesim(n):
    """adım sahnesinde n kart için (cx, cy, en, boy)"""
    if n == 1:
        return [(540, 790, 760, 720)]
    if n == 2:
        return [(290, 800, 470, 560), (790, 800, 470, 560)]
    if n == 3:
        return [(540, 600, 520, 400), (290, 1030, 430, 400), (790, 1030, 430, 400)]
    return [(290, 640, 460, 380), (790, 640, 460, 380), (290, 1030, 460, 380), (790, 1030, 460, 380)]


@lru_cache(maxsize=1)
def logo_resim():
    yol = os.path.join(KOK, "..", "gunluk_reels_v2", "logo.jpg")
    im = Image.open(yol).convert("RGB")
    k = im.width / 1254
    im = im.crop((int(30 * k), int(28 * k), int(1224 * k), int(1222 * k))).resize((1960, 1960), Image.LANCZOS)
    maske = Image.new("L", im.size, 0)
    ImageDraw.Draw(maske).ellipse([4, 4, 1955, 1955], fill=255)
    im = im.convert("RGBA")
    im.putalpha(maske)
    return im.resize((980, 980), Image.LANCZOS)


def logo(img, t, s):
    img.alpha_composite(Image.new("RGBA", img.size, (4, 10, 18, int(150 * yumusak(t / .4)))))
    g = yumusak(t / .45)
    boy = int(980 * (.86 + .14 * g))
    im = logo_resim()
    if boy != 980:
        im = im.resize((boy, boy), Image.LANCZOS)
    img.alpha_composite(im, (540 - boy // 2, 720 - boy // 2))
    hap(img, "Google Play  ·  App Store", 540, 1330, 42, BEYAZ, KOYU, (t - .35) / .35)
    hap(img, "LİNK PROFİLDE", 540, 1450, 48, t=(t - .55) / .35)


def sonraki(img, t, s):
    d = ImageDraw.Draw(img)
    yazi(img, "BİR SONRAKİ KONU", 540, 330, 104, BEYAZ, t / .3)
    yazi(img, "NE OLSUN?", 540, 470, 150, SARI, (t - .15) / .3)
    g = yumusak((t - .3) / .4)
    if g > 0:
        y = 830 + 8 * math.sin(t * 5)
        gx, gy = 300 * g, 190 * g
        d.polygon([(540 - gx * .45, y + gy * .8), (540 - gx * .62, y + gy * 1.6), (540 - gx * .05, y + gy * .9)], fill=BEYAZ)
        d.rounded_rectangle([540 - gx, y - gy, 540 + gx, y + gy], int(70 * g), fill=BEYAZ)
        for i in range(3):
            r = (26 + 8 * max(math.sin(t * 7 - i * 1.1), 0)) * g
            x = 540 + (i - 1) * 105
            d.ellipse([x - r, y - r, x + r, y + r], fill=LACI)
    hap(img, "YORUMLARA YAZ", 540, 1200, 56, t=(t - an(s, "yorum", 5)) / .35)


# ------------------------------------------------------------------ senaryo
SIRA = ["Bir", "İki", "Üç", "Dört"]


def liste_soyle(parcalar):
    if len(parcalar) == 1:
        return parcalar[0]
    return ", ".join(parcalar[:-1]) + " ve " + parcalar[-1]


def urun_soyle(u, marka_dus=False):
    m, c = uzunluk(u), cins(u)
    p = [x for x in u["kisa"].split() if not re.search(r"\d", x) and tr_kucuk(x) not in c.split()]
    if marka_dus and len(p) > 1 and u.get("marka") and tr_kucuk(p[0]).startswith(tr_kucuk(u["marka"].split()[0])):
        p = p[1:]
    elif marka_dus and len(p) == 1 and c:
        p = []
    ad = " ".join(p)
    if m and c:
        return f"{ad} {m} metre {c}"
    return f"{ad} {c}".strip()


def senaryo(veri, kok):
    U, rod, reel, boy, atis, govde = hazirla(veri, kok)
    n = len(U)
    takim = bool(rod and reel)
    # adımlar: (başlık, söylenen, ürünler, etiketler)
    adimlar = []
    if rod:
        cumle = "kamış. " + rod["kisa"]
        if boy or atis:
            def olcu(x, birim):
                m = re.search(r"(\d+(?:[.,]\d+)?(?:\s*-\s*\d+(?:[.,]\d+)?)?)\s*([a-zA-Z]*)", x)
                if not m:
                    return ""
                sayi, b_ = m.group(1).replace(" ", ""), tr_kucuk(m.group(2))
                return sayi + " " + (BIRIM.get(b_, birim) if b_ else birim)
            cumle += ", " + ", ".join(x for x in (olcu(boy, "santim") if boy else "",
                                                     (olcu(atis, "gram") + " atar") if atis and olcu(atis, "gram") else "") if x)
        cumle += "."
        if re.search(r"\bspin\b", tr_kucuk(rod["ad"])):
            cumle += " Spin avı için."
        elif re.search(r"\blrf\b", tr_kucuk(rod["ad"])):
            cumle += " LRF avı için."
        elif re.search(r"\bsurf\b", tr_kucuk(rod["ad"])):
            cumle += " Surf atışı için."
        adimlar.append(("KAMIŞ", cumle, [rod]))
    if reel:
        cumle = "makine. " + reel["kisa"] + (f", {govde} gövde." if govde else ".")
        if rod:
            cumle += " Kamışla aynı sette."
        adimlar.append(("MAKİNE", cumle, [reel]))
    kalan = [u for u in U if u is not rod and u is not reel]
    if not rod and not reel:
        while kalan and len(adimlar) < 2 and len(kalan) > 1:
            u = kalan.pop(0)
            adimlar.append((tr_buyuk(cins(u) or u["kisa"]), urun_soyle(u) + ".", [u]))
    if kalan:
        satir = kalan[:4]
        artan = len(kalan) - len(satir)
        ip = any(u["tur"] == "line" for u in kalan)
        baslik = "İP VE BAĞLANTI" if ip and all(u["tur"] == "line" or "fırdöndü" in cins(u) for u in kalan) else "TAMAMLAYICILAR"
        soz = ("ip ve bağlantı. " if baslik == "İP VE BAĞLANTI" else "tamamlayıcılar. ") + liste_soyle([urun_soyle(u, j > 0 and u.get('marka') == satir[j - 1].get('marka')) for j, u in enumerate(satir)]
                                                                                                  + ([f"{artan} parça daha"] if artan else []))
        soz += ". " + ("Sar, bağla, hazırsın." if ip else "Hepsi sette.")
        adimlar.append((baslik, soz, satir))
    adimlar = adimlar[:4]
    for i, a in enumerate(adimlar):
        adimlar[i] = (a[0], SIRA[i] + ": " + a[1], a[2])

    gorunen = [u for u in U if u["foto"]][:6]
    sahneler = []

    # 1 kanca
    if takim:
        kanca_s = "Kamışı bir yerden, makineyi başka yerden aldın. Kıyıya indin, ip oturmuyor, gün yarım kaldı."
        k_ust, k_alt = ("PARÇA PARÇA ALDIN", "TAKIM NEDEN", "UYUŞMUYOR?"), "makineyi"
    else:
        kanca_s = "Her şeyi ayrı ayrı aldın. Kıyıya indin, bir parça eksik, gün yarım kaldı."
        k_ust, k_alt = ("PARÇA PARÇA ALDIN", "BİR ŞEY HEP", "EKSİK Mİ?"), "kıyıya"

    def c_kanca(img, t, s):
        yazi(img, k_ust[0], 540, 300, 104)
        yazi(img, k_ust[1], 540, 430, 124, SARI)
        yazi(img, k_ust[2], 540, 555, 124, SARI)
        yer = ((250, 900, -12), (820, 860, 10), (300, 1130, 8), (790, 1120, -9))
        dagil = yumusak((t - an(s, k_alt)) / .6)
        for i, (u, (x, y, aci)) in enumerate(zip(gorunen[:4], yer)):
            yon = 1 if i % 2 else -1
            sx = x + (x - 540) * .35 * dagil + 6 * math.sin(t * 3 + i)
            sy = y + 30 * dagil * yon + 6 * math.cos(t * 2.5 + i)
            im = foto(u["foto"], 330, 260).rotate(aci + 14 * dagil * yon, expand=True, resample=Image.BICUBIC)
            img.alpha_composite(im, (int(sx - im.width / 2), int(sy - im.height / 2)))
        g = (t - an(s, "gün")) / .4
        if g > 0:
            isaret(img, 540, 1010, False, g, 62)
            hap(img, "GÜN YARIM KALDI", 540, 1205, 40, KIRMIZI, BEYAZ, g)
    sahneler.append(dict(ad="kanca", ciz=c_kanca, ufuk=690, en_az=3.6, ek=.35, metin=okut(kanca_s)))

    # 2 teşhis
    def c_teshis(img, t, s):
        yazi(img, "SORUN PARÇADA DEĞİL", 540, 330, 92, BEYAZ, t / .3)
        yazi(img, "UYUMDA" if takim else "EKSİKSİZ SETTE", 540, 470, 140, KIRMIZI, (t - an(s, "takım" if takim else "eksiksiz", 3)) / .3)
        g = yumusak((t - an(s, "takım" if takim else "eksiksiz", 3)) / .5)
        for i, (u, x) in enumerate(zip(gorunen[:2], (300, 780))):
            kart(img, u, x + (1 - g) * (i * 2 - 1) * 60, 830, 380, 380, 1, adli=False)
        if g > 0 and len(gorunen) > 1:
            d = ImageDraw.Draw(img)
            r = 54 * g
            d.ellipse([540 - r, 830 - r, 540 + r, 830 + r], fill=SARI)
            d.text((540, 830), "?", font=font(70), fill=KOYU, anchor="mm")
    sahneler.append(dict(ad="teshis", ciz=c_teshis,
                         metin="Sorun parçalarda değil, " + ("takımın uyumunda." if takim else "eksiksiz hazırlıkta.")))

    # 3 söz
    adet_yazi = f"{n} PARÇA · TEK SET" if n > 1 else "TEK ÜRÜN · KAMPANYA"
    adet_soz = (f"{sayi_oku(n).capitalize()} parça, tek set." if n > 1 else "Tek ürün, kampanya fiyatı.")

    def c_soz(img, t, s):
        yazi(img, adet_yazi, 540, 320, 120, SARI, t / .3)
        yazi(img, "1 DAKİKADAN KISA SÜREDE", 540, 465, 74, BEYAZ, (t - an(s, "1", 3)) / .3)
        yazi(img, "ANLATIYORUM", 540, 560, 84, SARI, (t - an(s, "anlatıyorum", 6)) / .3)
        m = len(gorunen)
        ust = min(m, 3)
        yer = [(540 + (i - (ust - 1) / 2) * 330, 860) for i in range(ust)]
        alt = m - ust
        yer += [(540 + (i - (alt - 1) / 2) * 330, 1150) for i in range(alt)]
        for i, (u, (x, y)) in enumerate(zip(gorunen, yer)):
            g = yumusak((t - .15 - i * .18) / .35)
            kart(img, u, x, y + (1 - g) * 120, 290, 260, g, adli=False)
    sahneler.append(dict(ad="soz", ciz=c_soz, metin=adet_soz + " 1|Bir dakikadan kısa sürede anlatıyorum."))

    # 4.. adımlar
    for no, (baslik, soz, urunler) in enumerate(adimlar, 1):
        def c_adim(img, t, s, no=no, baslik=baslik, urunler=urunler):
            baslik_adim(img, t, no, baslik, len(adimlar))
            if len(urunler) == 1:
                u = urunler[0]
                g = yumusak((t - .2) / .5)
                if u["tur"] == "rod":
                    kart(img, u, 540, 800, 580, 800, g)
                    for j, (e, x) in enumerate(zip(u["etiketler"], (220, 860))):
                        hap(img, e, x, 640, 44, t=(t - an(s, re.sub(r"\D.*", "", e) or "x", 5 + 2 * j)) / .35)
                    if re.search(r"\b(spin|lrf|surf)\b", tr_kucuk(u["ad"])):
                        hap(img, tr_buyuk(re.search(r"\b(spin|lrf|surf)\b", tr_kucuk(u["ad"])).group(1)) + " AVI",
                            540, 1290, 40, YESIL, BEYAZ, (t - an(s, re.search(r"\b(spin|lrf|surf)\b", tr_kucuk(u["ad"])).group(1), 99)) / .35)
                else:
                    kart(img, u, 540, 790, 760, 640, g)
                    for e in u["etiketler"]:
                        hap(img, e, 540, 1180, 46, t=(t - an(s, re.sub(r"\D.*", "", e) or "x", 4)) / .35)
                    if u["tur"] == "reel" and rod:
                        hap(img, "KAMIŞLA AYNI SETTE", 540, 1270, 36, YESIL, BEYAZ, (t - an(s, "kamışla", 99)) / .35)
            else:
                yer = yerlesim(len(urunler))
                for j, (u, (x, y, e, b)) in enumerate(zip(urunler, yer)):
                    anahtar = tr_kucuk(u["kisa"].split()[0])
                    g = yumusak((t - an(s, anahtar, 0) + .25) / .4)
                    kart(img, u, x, y + (1 - g) * 80, e, b, g)
                son = "sar" if "Sar," in s.metin else "hepsi"
                hap(img, "SAR, BAĞLA, HAZIRSIN" if son == "sar" else "HEPSİ SETTE", 540, 1300, 38, YESIL, BEYAZ, (t - an(s, son, 99)) / .35)
        sahneler.append(dict(ad=f"adim{no}", ciz=c_adim, ek=.3, en_az=3.6, metin=okut(soz)))

    # fiyat
    eski, yeni, yuzde = float(veri.get("eski") or 0), float(veri["yeni"]), int(round(float(veri.get("yuzde") or 0)))
    SET_K = "sette" if n > 1 else "kampanyada"
    indirimli = eski > yeni + .5

    def c_fiyat(img, t, s):
        if indirimli:
            yazi(img, "TEK TEK ALSAN", 540, 330, 92, BEYAZ, t / .3)
            k = (t - an(s, "alsan", 2) - .2) / .35
            if k > 0:
                yazi(img, para(eski), 540, 480, 110, (220, 230, 242), k)
                g = yumusak((t - an(s, SET_K, 5)) / .4)
                if g > 0:
                    ImageDraw.Draw(img).line([(250, 500), (250 + 580 * g, 455)], fill=KIRMIZI, width=14)
        k2 = (t - an(s, SET_K, 0)) / .35
        if k2 > 0:
            b = yumusak(k2)
            d = ImageDraw.Draw(img)
            e, h = 860 * (.8 + .2 * b), 330 * (.8 + .2 * b)
            d.rounded_rectangle([540 - e / 2, 820 - h / 2, 540 + e / 2, 820 + h / 2], 48, fill=KIRMIZI, outline=SARI, width=10)
            hap(img, "SETTE" if n > 1 else "KAMPANYADA", 540, 640, 48, t=k2)
            yazi(img, para(yeni), 540, 830 + 4 * math.sin(t * 3), 190, BEYAZ, k2, en_fazla=800)
            if yuzde > 0:
                hap(img, f"%{yuzde} İNDİRİM", 540, 1080, 54, YESIL, BEYAZ, (t - an(s, SET_K, 0) - .6) / .35)
    fiyat_s = ((f"Tek tek alsan {para_soyle(eski)} lira. " if indirimli else "") +
               ("Sette " if n > 1 else "Kampanyada ") + f"{para_soyle(yeni)} lira.")
    sahneler.append(dict(ad="fiyat", ciz=c_fiyat, en_az=6.2, ek=1.6, metin=fiyat_s))

    # soru
    def c_soru(img, t, s):
        yazi(img, "ŞİMDİ SEN SÖYLE", 540, 300, 66, BEYAZ, t / .3)
        yazi(img, "İLK TAKIMIN", 540, 420, 120, SARI, (t - .15) / .3)
        d = ImageDraw.Draw(img)
        for i, ad in enumerate(("PARÇA PARÇA", "HAZIR SET")):
            g = yumusak((t - an(s, "parça", 5) + .2 - i * .2) / .35)
            if g <= 0:
                continue
            y = 680 + i * 220
            x = ara(1100, 0, g)
            d.rounded_rectangle([140 + x, y - 85, 940 + x, y + 85], 38, fill=(14, 40, 72), outline=SARI, width=6)
            d.text((540 + x, y), ad + " ?", font=font(84), fill=BEYAZ, anchor="mm")
    sahneler.append(dict(ad="soru", ciz=c_soru, ek=1.0, metin="Soru: ilk takımını nasıl aldın? Parça parça mı, hazır set mi?"))

    # kapanış
    def c_kapanis(img, t, s):
        d = ImageDraw.Draw(img)
        yazi(img, "CEVABIN?", 540, 330, 140, BEYAZ, t / .3)
        hap(img, "YORUMLARA YAZ", 540, 480, 52, t=(t - .2) / .35)
        k = (t - an(s, "kaydet", 3)) / .4
        if k > 0:
            b = yumusak(k)
            y = 620 + 8 * math.sin(t * 5)
            d.polygon([(450, y), (630, y), (630, y + 230 * b), (540, y + 165 * b), (450, y + 230 * b)], fill=SARI)
            yazi(img, "KAYDET", 540, 960, 140, SARI, k)
            yazi(img, "Takım kurarken lazım olacak", 540, 1080, 44, BEYAZ, k, "ince")
        hap(img, "SET: KIYIDANAV.COM", 540, 1200, 44, BEYAZ, KOYU, (t - an(s, "set", 10)) / .35)
    sahneler.append(dict(ad="kapanis", ciz=c_kapanis, ek=.3,
                         metin="Cevabını yorumlara yaz. Kaydet, takım kurarken lazım olacak. Set kiyidanav.com'da.|kıyıdanav_nokta_com'da."))
    sahneler.append(dict(ad="sonraki", ciz=sonraki, ek=.15, metin="Bir sonraki konu ne olsun? Yorumlara yaz."))
    sahneler.append(dict(ad="logo", ciz=logo, en_az=2.6, metin=""))
    return sahneler, U, adimlar


def aciklama(veri, U, adimlar):
    eski, yeni, yuzde = float(veri.get("eski") or 0), float(veri["yeni"]), int(round(float(veri.get("yuzde") or 0)))
    satir = ["🎣 Parça parça aldın, takım neden uyuşmuyor?", "",
             "Kıyıda bir parça uymayınca gün yarım kalıyor. Sorun parçalarda değil, takımın uyumunda.", ""]
    for i, (baslik, _, urunler) in enumerate(adimlar):
        satir.append(f"{i + 1}️⃣ {baslik.capitalize()}: " + " + ".join(u["kisa"] + (f" ({u['alt'].lower()})" if u.get("alt") else "") for u in urunler))
    satir.append("")
    satir.append(f"💸 Tek tek {para(eski)} → sette {para(yeni)}" + (f" (%{yuzde} indirim)" if yuzde > 0 else "") if eski > yeni + .5
                 else f"💸 Sette {para(yeni)}")
    satir += ["", "❓ İlk takımını nasıl aldın: parça parça mı, hazır set mi? Yorumlara yaz 👇",
              "📌 Kaydet, takım kurarken lazım olacak.", "🗳️ Bir sonraki konu ne olsun? Yorumlara yaz.", "",
              "Set kiyidanav.com'da, meran bugün nasıl KıyıdanAv uygulamasında.", "",
              "#oltatakımı #kampanya #balıkçılık #oltabalıkçılığı #kiyidanav"]
    return "\n".join(satir)


# ------------------------------------------------------------------ üretim
_IS = None


def _kare_is(is_):
    sahne, toplam = _IS
    i, n, gecen = is_
    s = sahne[i]
    t = n / FPS
    return kare(s, t, gecen + t, toplam).tobytes()


def uret(tanimlar, cikti, onizle=False):
    klasor = os.path.join(os.path.dirname(os.path.abspath(cikti)), "ses")
    os.makedirs(klasor, exist_ok=True)
    sahne = [motor.Sahne(d) for d in tanimlar]

    async def hepsi():
        return [await motor.seslendir(s, klasor) for s in sahne]
    wavlar = asyncio.run(hepsi())
    for s in sahne:
        s.sure = round(s.sure * FPS) / FPS
    # 60 sn sınırı: önce "sonraki", sonra "teshis" çıkarılır
    for ad in ("sonraki", "teshis"):
        if sum(s.sure for s in sahne) <= EN_UZUN:
            break
        j = next((k for k, s in enumerate(sahne) if s.ad == ad), None)
        if j is not None:
            print(f"süre sınırı: {ad} sahnesi çıkarıldı")
            del sahne[j], wavlar[j]
    toplam = sum(s.sure for s in sahne)
    print("sureler:", " ".join(f"{s.ad}={s.sure:.1f}" for s in sahne), f"| toplam {toplam:.1f} sn")

    if onizle:
        sut = 6
        sayfa = Image.new("RGB", (300 * sut, 534 * math.ceil(len(sahne) * 2 / sut)))
        gecen, j = 0, 0
        for s in sahne:
            for oran in (.3, .85):
                t = s.sure * oran
                sayfa.paste(kare(s, t, gecen + t, toplam).resize((300, 534), Image.LANCZOS), (j % sut * 300, j // sut * 534))
                j += 1
            gecen += s.sure
        sayfa.save(os.path.join(os.path.dirname(os.path.abspath(cikti)), "onizleme.jpg"), quality=88)
        return sahne, toplam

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
         "-crf", "20", "-maxrate", "12M", "-bufsize", "24M", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "160k",
         "-ar", "48000", "-ac", "2", "-movflags", "+faststart", cikti], stdin=subprocess.PIPE)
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
    if ff.wait() != 0:
        raise SystemExit("ffmpeg hata verdi")
    # kapak: ilk kare (hook)
    kare(sahne[0], .05, .05, toplam).save(os.path.join(os.path.dirname(os.path.abspath(cikti)), "kapak.jpg"), quality=93)
    print("bitti:", cikti)
    return sahne, toplam


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("is_json")
    ap.add_argument("cikti")
    ap.add_argument("--onizle", action="store_true")
    ap.add_argument("--aciklama")
    ap.add_argument("--senaryo", help="senaryo metnini bu dosyaya yaz")
    a = ap.parse_args()
    veri = json.load(open(a.is_json, encoding="utf-8"))
    tanim, U, adimlar = senaryo(veri, os.path.dirname(os.path.abspath(a.is_json)))
    for yol in (a.cikti, a.senaryo, a.aciklama):
        if yol:
            os.makedirs(os.path.dirname(os.path.abspath(yol)), exist_ok=True)
    if a.senaryo:
        with open(a.senaryo, "w", encoding="utf-8") as f:
            for d in tanim:
                if d["metin"]:
                    f.write(f"{d['ad']}: " + " ".join(p.split("|")[0] for p in d["metin"].split()) + "\n")
    if a.aciklama:
        open(a.aciklama, "w", encoding="utf-8").write(aciklama(veri, U, adimlar) + "\n")
    os.makedirs(os.path.dirname(os.path.abspath(a.cikti)), exist_ok=True)
    uret(tanim, a.cikti, a.onizle)
