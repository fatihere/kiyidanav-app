# -*- coding: utf-8 -*-
"""Kisa, hikayeli gunluk Reels (26.12.2026, kullanici onayladi; ~23 sn).

Neden: Instagram analizinde ~57 sn'lik videolar ortalama 7-13 sn izleniyordu, uygulama ekrani 6. saniyede geliyordu.
Akis : gercek atis goruntusuyle hikaye (6 metin, 4 kurgu) -> 3 mera (ad + mesafe) -> ipucu + uygulama + soru -> logo.
gunluk_v2.py'nin cizim/ses/uretim islevlerini kullanir. Hata verirse gunluk_reels.sh uzun bicime (gunluk_v2.py) doner.

  python kisa.py secilen.json cikti.mp4 --tarih 2026-12-26 --font DIR --logo logo.jpg --arkaplan atis.mp4 [--aciklama a.txt] [--onizle]
"""
import argparse, datetime as dt, json, os, re, subprocess, sys
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gunluk_v2 as g  # noqa: E402
import motor, senaryolar  # noqa: E402
from senaryolar import KAV, KAV_DA, SORULAR, ara, aralik, sayi, sec  # noqa: E402

W, H, FPS = g.W, g.H, g.FPS

# Kurgu, atis videosuna gore: (sahne ani, videodaki sn, yakinlastirma, merkez x, merkez y, hiz).
# atis.mp4: atis 2,3-3,6. sn. atis2.mp4 (26.12.2026): atis 2,3-2,8. sn; 6,0-6,4 arasi hizli yakinlasma var, planlar bunu kesmez.
KURGULAR = {
    "atis": {
        "atis":    [(0.0, 2.35, 1.00, .50, .50, 1.0), (2.0, 5.2, 1.45, .30, .56, .8)],
        "atis_yk": [(0.0, 2.35, 1.40, .62, .52, 1.0), (2.0, 5.2, 1.00, .50, .50, .8)],
        "bekle":   [(0.0, 5.0, 1.55, .38, .55, .8), (2.0, 2.35, 1.00, .50, .50, 1.0)],
        "genis":   [(0.0, 5.4, 1.00, .50, .50, .8), (2.0, 2.35, 1.40, .62, .52, 1.0)],
        "son":     [(0.0, 6.9, 1.15, .45, .55, .55)],
    },
    "atis2": {
        "atis":    [(0.0, 1.75, 1.60, .66, .50, 1.0), (2.2, 4.0, 1.35, .52, .50, .45)],
        "atis_yk": [(0.0, 1.90, 1.70, .68, .50, 1.0), (2.0, 3.6, 1.00, .50, .50, .5)],
        "bekle":   [(0.0, 6.42, 1.00, .50, .50, .35), (2.0, 1.75, 1.60, .66, .50, 1.0)],
        "genis":   [(0.0, 3.4, 1.00, .50, .50, .8), (2.0, 1.75, 1.60, .66, .50, 1.0)],
        "son":     [(0.0, 2.9, 1.25, .50, .50, .36)],
    },
}
KLIP = "atis"           # --arkaplan dosyasinin adi
KESIM = {"atis2": 5.95}  # bu saniyeden once baslayan plan bu saniyeyi gecmez


def hikayeler(o):
    """kart: a = kartin belirdigi sozcuk, ust/alt = ekrandaki iki satir, b = alt satirin sozcugu. Ilk kartin ustu ilk karede hazirdir."""
    n, mera, yakin = o["en_kisa"], o["ey"]["mera"], o["yakin"]
    return [
        dict(id="en-uzaga", kurgu="atis",
             metin=(f"En uzağa attın. Üç saat bekledin, tek vuruş yok. Balık ise {sayi(n)} metredeydi!" if yakin else
                    f"Kısa attın. Üç saat bekledin, tek vuruş yok. Balık ise {sayi(n)} metreden sonra başlıyordu!"),
             kart=[dict(ust="EN UZAĞA ATTIN" if yakin else "KISA ATTIN", alt="TEK VURUŞ YOK", b="tek"),
                   dict(a="Balık", ust="BALIK", alt=f"{n} METREDEYDİ" if yakin else f"{n} METREDEN SONRA", b=str(n))],
             ac=("En uzağa attın, tek vuruş yok mu? Bugün balık sandığından yakın." if yakin else
                 "Kısa attın, tek vuruş yok mu? Bugün balık daha açıkta.")),
        dict(id="yanindaki", kurgu="bekle",
             metin="Yanındaki balık çekiyor, sen bekliyorsun. Takım aynı, yem aynı. Fark sadece attığın mesafede!",
             kart=[dict(ust="O ÇEKİYOR", alt="SEN BEKLİYORSUN", b="sen"), dict(a="Takım", ust="TAKIM AYNI", alt="YEM AYNI", b="yem"),
                   dict(a="Fark", ust="FARK", alt="MESAFEDE", b="attığın")],
             ac="Yanındaki balık çekiyor, sen bekliyorsun. Fark takımda değil, attığın mesafede."),
        dict(id="guzel-atis", kurgu="atis_yk",
             metin=(f"Güzel atış! Ama balık orada olmayabilir. Bugün {mera} merasında {sayi(n)} metreden başlıyor!" if yakin else
                    f"Güzel atış! Ama bugün yetmeyebilir. En yakın balık {mera} merasında, {sayi(n)} metrede!"),
             kart=[dict(ust="GÜZEL ATIŞ!", alt="AMA BALIK NEREDE?" if yakin else "AMA YETER Mİ?", b="Ama"),
                   dict(a="Bugün" if yakin else "yakın", ust=mera.upper(), alt=f"{n} METREDE", b=str(n))],
             ac=f"Güzel atış, ama balık orada mı? Bugün {mera} merasında büyük balık {n} metreden başlıyor."),
        dict(id="erken-kalktin", kurgu="genis",
             metin="Erkenden kalktın, meraya indin, eli boş döndün. Çünkü balık, attığın yerde değildi!",
             kart=[dict(ust="ERKENDEN KALKTIN", alt="ELİ BOŞ DÖNDÜN", b="eli"), dict(a="Çünkü", ust="BALIK", alt="ORADA DEĞİLDİ", b="attığın")],
             ac="Erkenden kalktın, eli boş mu döndün? Balık attığın yerde olmayabilir."),
        dict(id="dun-vardi", kurgu="atis",
             metin="Dün balık çıkan yerde, bugün tek vuruş yok. Rüzgâr değişti, balık da yer değiştirdi!",
             kart=[dict(ust="DÜN BALIK VARDI", alt="BUGÜN VURUŞ YOK", b="bugün"), dict(a="Rüzgâr", ust="RÜZGÂR DEĞİŞTİ", alt="BALIK YER DEĞİŞTİ", b="balık")],
             ac="Dün balık çıkan yerde bugün vuruş yok mu? Rüzgâr değişir, balık da yer değiştirir."),
        dict(id="orada-mi", kurgu="bekle",
             metin="Attın, misinayı gerdin, bekliyorsun. Peki balık gerçekten orada mı? Tahmin etme, mesafeyi bil!",
             kart=[dict(ust="ATTIN, BEKLİYORSUN", alt="BALIK ORADA MI?", b="Peki"), dict(a="Tahmin", ust="TAHMİN ETME", alt="MESAFEYİ BİL", b="mesafeyi")],
             ac="Attın, bekliyorsun. Peki balık gerçekten orada mı? Tahmin etme, mesafeyi bil."),
    ]


def ipuclari(o):
    if o["dalga"] >= .8:  # sert dalgada kaya uyarisi zorunlu
        return [dict(id="dalga", metin="Dalga sertse, kayaya çıkma.", ust="DALGA SERTSE", alt="KAYAYA ÇIKMA", b="kayaya", ac="❌ Dalga sertse kayaya çıkma.")]
    L = [dict(id="mesafe-degistir", metin="Yarım saat vuruş yoksa, mesafeyi değiştir.", ust="VURUŞ YOKSA", alt="MESAFEYİ DEĞİŞTİR", b="mesafeyi",
              ac="✅ Yarım saat vuruş yoksa mesafeyi değiştir."),
         dict(id="safak", metin="Gün doğumunu ve gün batımını kaçırma.", ust="ŞAFAK VE AKŞAM", alt="KAÇIRMA", b="kaçırma",
              ac="✅ Gün doğumu ve gün batımı en verimli saatler.")]
    L.insert(0, dict(id="once-yakin", metin="Önce yakına at, sonra uzağa aç.", ust="ÖNCE YAKINA", alt="SONRA UZAĞA", b="sonra",
                     ac="✅ Önce yakına at, sonra uzağa aç.") if o["yakin"] else
             dict(id="aciga", metin="Bugün kurşunu açığa at.", ust="BUGÜN", alt="AÇIĞA AT", b="açığa", ac="✅ Bugün kurşunu açığa at."))
    return L


UYGULAMA = [
    dict(id="kendi-meran", metin=f"Kendi meranı {KAV_DA} ücretsiz gör.", ust="KENDİ MERANI GÖR"),
    dict(id="her-sabah", metin=f"Mesafeyi her sabah {KAV} hesaplıyor, ücretsiz.", ust="HER SABAH HESAPLANIR"),
    dict(id="haritadan", metin=f"Meran listede yoksa {KAV_DA} haritadan seç.", ust="HARİTADAN MERANI SEÇ"),
]
SIRA = ["Bir", "İki", "Üç"]


def senaryo(veri, tarih):
    o = senaryolar.ozet(veri)
    K, P = hikayeler(o), ipuclari(o)
    return dict(o=o, hikaye=K[sec(21, len(K), tarih, sabit=True)], ip=P[sec(22, len(P), tarih)], uyg=UYGULAMA[sec(23, len(UYGULAMA), tarih)],
                soru=SORULAR[sec(24, len(SORULAR), tarih)], kalip=sec(25, 2, tarih))


# ------------------------------------------------------------------ gercek goruntu kareleri
KARELER = None
_eski_kare = g.kare


def plan(kurgu, t):
    b, kaynak, z, mx, my, hiz = [k for k in KURGULAR[KLIP][kurgu] if t >= k[0]][-1]
    ad = sorted(os.listdir(KARELER)) if not hasattr(plan, "ad") else plan.ad
    plan.ad = ad
    kesim = KESIM.get(KLIP, 1e9)
    konum = min((kaynak + (t - b) * hiz) * FPS, kesim * FPS if kaynak < kesim else 1e9, len(ad) - 1)
    ac = lambda n: Image.open(os.path.join(KARELER, ad[min(n, len(ad) - 1)])).convert("RGBA")  # noqa: E731
    img = ac(int(konum))
    if hiz <= .5 and konum % 1:  # agir cekimde kareler takilmasin: iki kare arasi gecis
        img = Image.blend(img, ac(int(konum) + 1), konum % 1)
    z *= 1 + .012 * (t - b)  # cok yavas yaklasma: goruntu bitse de sahne donmasin
    cw, ch = W / z, H / z
    x, y = min(max(mx * W - cw / 2, 0), W - cw), min(max(my * H - ch / 2, 0), H - ch)
    return img.resize((W, H), Image.BICUBIC, box=(x, y, x + cw, y + ch))


# Gercek av fotografi (26.12.2026, kullanici verdi; isimler ve hesaplar onun yazdigi gibi). Yalniz ayni gunun atis videosuyla kullanilir.
SONUC = {"atis2": dict(foto="sonuc_atis2.jpg", ust="MERAYA BAKTIK", alt="BALIĞI ALDIK", b="balığı", metin=f"Biz {KAV_DA} meraya baktık, balığı aldık!",
                       etiket=[(285, "Fatih Eren YÜKSEL", "Kiyidanav", (255, 255, 255)), (795, "Halil İbrahim ÖZTÜRK", "Kiyidabirivar", (255, 140, 40))])}


def sonuc_foto():
    """Fotograf kirpilmadan, y=40'tan; cevresi ayni fotografin bulanigi. Etiketler dizlerin altinda: yuz, balik ve altyazi kapanmaz."""
    if not hasattr(sonuc_foto, "img"):
        b = SONUC[KLIP]
        f = Image.open(os.path.join(os.path.dirname(os.path.abspath(__file__)), b["foto"])).convert("RGB").resize((W, 1440), Image.LANCZOS)
        img = f.resize((W * H // 1440, H)).crop(((W * H // 1440 - W) // 2, 0, (W * H // 1440 + W) // 2, H)).filter(ImageFilter.GaussianBlur(30))
        img = Image.blend(img, Image.new("RGB", (W, H), (8, 12, 22)), .35)
        maske = Image.new("L", (W, 1440), 255)
        dm = ImageDraw.Draw(maske)
        for i in range(90):  # ust ve alt kenar yumusak gecis
            dm.line([(0, i), (W, i)], fill=int(255 * i / 90))
            dm.line([(0, 1439 - i), (W, 1439 - i)], fill=int(255 * i / 90))
        img.paste(f, (0, 40), maske)
        img = img.convert("RGBA")
        d = ImageDraw.Draw(img)
        for x, ad, hesap, renk in b["etiket"]:
            f1, f2 = g.font(44), g.font(36, "alt")
            en = max(f1.getlength(ad), f2.getlength(hesap)) / 2 + 26
            d.polygon([(x - 18, 872), (x + 18, 872), (x, 848)], fill=renk)
            d.rounded_rectangle([x - en, 870, x + en, 980], 20, fill=(10, 16, 28), outline=renk, width=5)
            d.text((x, 906), ad, font=f1, fill=g.BEYAZ, anchor="mm")
            d.text((x, 950), hesap, font=f2, fill=renk, anchor="mm")
        sonuc_foto.img = img
    return sonuc_foto.img.copy()


def kare(s, t, genel_t, toplam):
    if s.tur == "foto":
        img = sonuc_foto()
        s.ciz(img, t, s)
        ImageDraw.Draw(img).text((W / 2, 110), g.HESAP, font=g.font(34, "alt"), fill=(255, 255, 255, 230), anchor="mm")
        g.altyazi(img, s, t)
        ImageDraw.Draw(img).rectangle([0, 0, int(W * genel_t / toplam), 9], fill=g.PALETLER[s.palet]["vurgu"])
        return img.convert("RGB")
    if s.tur != "plan":
        return _eski_kare(s, t, genel_t, toplam)
    img = plan(s.kurgu, t)
    img.alpha_composite(g._video_karartma())
    s.ciz(img, t, s)
    ImageDraw.Draw(img).text((W / 2, 130), g.HESAP, font=g.font(34, "alt"), fill=(255, 255, 255, 200), anchor="mm")
    g.altyazi(img, s, t)
    ImageDraw.Draw(img).rectangle([0, 0, int(W * genel_t / toplam), 9], fill=g.PALETLER[s.palet]["vurgu"])
    return img.convert("RGB")


def bul(metin, soz, sonra=0):
    """gunluk_v2.anahtar gibi, ama sozcuk metinde yoksa hata verir (yanlis zamanlama sessiz kalmasin)"""
    i = g.anahtar(metin, soz, sonra)
    if not g._sade(metin.split()[i]).startswith(g._sade(soz)):
        raise ValueError(f"'{soz}' metinde yok: {metin}")
    return i


# ------------------------------------------------------------------ sahneler
def sahneler(veri, tarih, logo):
    sn = senaryo(veri, tarih)
    o, hk, ip, uy, sr = (sn[k] for k in ("o", "hikaye", "ip", "uyg", "soru"))
    print("kisa senaryo:", f"hikaye={hk['id']} ipucu={ip['id']} uygulama={uy['id']} soru={sr['id']} kalip={sn['kalip']}")
    pal = g.palet_sirasi(tarih, 11)
    S = []

    def ekle(ad, metin, ciz, p, tur, ek=.1, en_az=0.0, kurgu=None):
        S.append(dict(ad=ad, metin=metin, ciz=ciz, palet=p, en_az=en_az, ek=ek, tur=tur, kurgu=kurgu))

    # 1 hikaye
    kartlar, i0 = [], 0
    for k in hk["kart"]:
        i0 = bul(hk["metin"], k["a"], i0) if "a" in k else 0
        kartlar.append((i0, bul(hk["metin"], k["b"], i0), k))

    def c_hikaye(img, t, s):
        j = max(j for j, (a, _, _) in enumerate(kartlar) if j == 0 or t >= s.an(a) - .05)
        a, b, k = kartlar[j]
        g.yazi(img, k["ust"], W / 2, 330, 150, t=1 if j == 0 else (t - s.an(a) + .1) * 5)
        g.yazi(img, k["alt"], W / 2, 495, 165, g.PALETLER[s.palet]["vurgu"], t=(t - s.an(b) + .1) * 5)
    ekle("kanca", hk["metin"], c_hikaye, pal[0], "plan", kurgu=hk["kurgu"])

    # 2-4 meralar (takim yalniz ekranda)
    for i, mm in enumerate(o["m"]):
        mn, mx = aralik(mm["buyuk"])
        metin = f"{SIRA[i]}: {mm['mera']}. " + (f"Büyük balık {ara(mn, mx)} metrede." if sn["kalip"] == 0 else f"Kurşunu {ara(mn, mx)} metreye at.")
        ib = bul(metin, "Büyük" if sn["kalip"] == 0 else "Kurşunu")
        yer = mm["mera"] + (f", {mm['il']}" if mm.get("il") and mm["il"] not in mm["mera"] else "")

        def c_mera(img, t, s, mm=mm, i=i, yer=yer, ib=ib):
            p = g.PALETLER[s.palet]
            d = ImageDraw.Draw(img)
            g.yazi(img, "BUGÜN NEREYE ATMALI?", W / 2, 250, 64)
            d.ellipse([90, 320, 190, 420], fill=p["vurgu"])
            d.text((140, 372), str(i + 1), font=g.font(80), fill=g.KOYU, anchor="mm")
            d.text((215, 372), yer.upper(), font=g.font(44, "alt"), fill=g.BEYAZ, anchor="lm")
            g.yazi(img, mm["mera"].upper(), W / 2, 520, 150, t=motor.yumusak(t * 4))
            g.kesit(img, mm, (110, 660, W - 110, 1080), t - s.an(ib) + .3, p["vurgu"])
            if mm.get("takim") and t > s.an(ib) + .5:
                g.hap(img, mm["takim"], W / 2, 1205, 44, zemin=g.BEYAZ, t=(t - s.an(ib) - .5) * 3)
        ekle(f"mera{i + 1}", metin, c_mera, pal[3 + i], "manzara_ust")

    # gercek sonuc fotografi (yalniz fotografi olan atis videosunda)
    if KLIP in SONUC:
        b = SONUC[KLIP]
        ib2 = bul(b["metin"], b["b"])

        def c_sonuc(img, t, s):
            g.yazi(img, b["ust"], W / 2, 205, 100)
            g.yazi(img, b["alt"], W / 2, 305, 110, (255, 140, 40), t=(t - s.an(ib2) + .1) * 4)
        ekle("sonuc", b["metin"], c_sonuc, pal[6], "foto", ek=.4)

    # 5 son: ipucu + uygulama + soru (gercek goruntu ustunde)
    son = f"{ip['metin']} {uy['metin']} {sr['metin']}"
    n1 = len(ip["metin"].split())
    n2 = n1 + len(uy["metin"].split())
    ip_b, q2, q3 = bul(son, ip["b"]), bul(son, sr["a2"], n2), bul(son, "Yorumlara", n2)

    def c_son(img, t, s):
        V = g.PALETLER[s.palet]["vurgu"]
        if t < s.an(n1) - .05:
            g.yazi(img, ip["ust"], W / 2, 330, 150)
            g.yazi(img, ip["alt"], W / 2, 490, 150, V, t=(t - s.an(ip_b) + .1) * 4)
        elif t < s.an(n2) - .05:
            g.yazi(img, uy["ust"], W / 2, 350, 130, t=(t - s.an(n1) + .1) * 4)
            g.hap(img, "KIYIDANAV · ÜCRETSİZ", W / 2, 510, 54, t=(t - s.an(n1) - .3) * 3)
        else:
            g.yazi(img, sr["s1"], W / 2, 340, 140, t=(t - s.an(n2) + .1) * 4)
            g.yazi(img, sr["s2"], W / 2, 500, 170, V, t=(t - s.an(q2) + .1) * 4)
            if t > s.an(q3):
                g.hap(img, "YORUMLARA YAZ", W / 2, 670, 54, zemin=g.BEYAZ, t=(t - s.an(q3)) * 3)
    ekle("son", son, c_son, pal[7], "plan", kurgu="son")

    # 6 logo
    def c_logo(img, t, s):
        if logo:
            lg = logo.resize((820, int(820 * logo.height / logo.width)), Image.LANCZOS)
            img.alpha_composite(lg, (int(W / 2 - lg.width / 2), int(H / 2 - lg.height / 2)))
    ekle("logo", "", c_logo, pal[9], "logo", en_az=1.0)
    return S


def aciklama_metni(veri, tarih):
    sn = senaryo(veri, tarih)
    ay = ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran", "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"][tarih.month - 1]
    satir, iller = [], []
    for i, mm in enumerate(sn["o"]["m"]):
        yer = mm["mera"] + (f" ({mm['il']})" if mm.get("il") and mm["il"] not in mm["mera"] else "")
        mn, mx = aralik(mm["buyuk"])
        satir.append(f"{['1️⃣', '2️⃣', '3️⃣'][i]} {yer}: büyük balık {mn}–{mx} m" + (f" ({mm['takim'].replace(' · ', ', ')})" if mm.get("takim") else ""))
        e = "#" + re.sub(r"[^\wçğıöşü]", "", (mm.get("il") or "").replace("İ", "i").replace("I", "ı").lower())
        if len(e) > 2 and e not in iller:
            iller.append(e)
    return "\n".join([
        f"🎣 BUGÜN BALIK KAÇ METREDE? ({tarih.day} {ay})", "", sn["hikaye"]["ac"], "", *satir, "", sn["ip"]["ac"], "", sn["soru"]["ac"],
        "📲 Kendi meran için ücretsiz KıyıdanAv: kiyidanav.com/uygulama · link profilde.", "",
        " ".join(["#balıkavı", "#kıyıdanav", "#surfcasting"] + iller)])


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("secilen")
    ap.add_argument("cikti")
    ap.add_argument("--tarih", default=dt.date.today().isoformat())
    ap.add_argument("--font", default=".")
    ap.add_argument("--logo")
    ap.add_argument("--arkaplan", required=True, help="gercek atis videosu (mp4)")
    ap.add_argument("--aciklama")
    ap.add_argument("--onizle", action="store_true")
    a = ap.parse_args()
    g.FONT_DIR = a.font
    g.kare = kare
    KLIP = os.path.splitext(os.path.basename(a.arkaplan))[0]
    if KLIP not in KURGULAR:
        sys.exit(f"{KLIP}: kurgu tanimli degil (KURGULAR)")
    veri, tarih = json.load(open(a.secilen, encoding="utf-8")), dt.date.fromisoformat(a.tarih)
    if a.aciklama:
        open(a.aciklama, "w", encoding="utf-8").write(aciklama_metni(veri, tarih) + "\n")
    KARELER = os.path.join(os.path.dirname(os.path.abspath(a.cikti)), "kisa_kareler_" + KLIP)
    os.makedirs(KARELER, exist_ok=True)
    if not os.listdir(KARELER):
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", a.arkaplan, "-vf",
                        f"scale={W}:{H}:flags=lanczos,fps={FPS},eq=contrast=1.06:saturation=1.15", "-q:v", "2",
                        os.path.join(KARELER, "%04d.jpg")], check=True)
    logo = Image.open(a.logo).convert("RGBA") if a.logo else None
    g.uret(sahneler(veri, tarih, logo), a.cikti, a.onizle)
