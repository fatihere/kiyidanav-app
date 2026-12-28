# -*- coding: utf-8 -*-
"""Gunluk Reels senaryo havuzu (17.12.2026).

Her gun ayni konusma olmasin diye her sahnenin birden cok metni var:
  kanca (8) · kopru (5) · neden (4) · mera cumlesi (4 kalip x 4 sira sozu) · ipucu (dogru/yanlis) · kaydet (4) · soru (4)
Secim tarihe baglidir (her bolumun kendi sabit karisik sirasi): kanca 8 gunde bir, kopru 5 gunde bir doner;
her bolum kendi turunu ayri karistirdigi icin ayni birlesim pratikte tekrar etmez.
Metinler gunun verisine uyar: balik yakindaysa "bugun degil", uzaktaysa "bugun oyle"; dalga sertse kaya uyarisi zorunlu,
deniz durgunsa "deniz carsaf" ipucu gibi. Sayilar ses icin yaziya cevrilir (kelime(ekran, soylenen)).

Ekran satiri: dict(m=yazi, y=, boy=, renk="b"|"v"|"k", a=sozcuk, tip="yazi"|"hap"|"damga")
  a: satirin belirecegi an = konusmada bu sozcukle baslayan ilk kelime (gunluk_v2.anahtar_an).
"""
import random
import re

# ------------------------------------------------------------------ sayi -> yazi (ses icin)
BIR = ["", "bir", "iki", "üç", "dört", "beş", "altı", "yedi", "sekiz", "dokuz"]
ON = ["", "on", "yirmi", "otuz", "kırk", "elli", "altmış", "yetmiş", "seksen", "doksan"]


def buyut(s):
    """Türkçe büyük harf: i -> İ, ı -> I (Python upper() 'Rize'yi RIZE yapıyordu)"""
    return s.replace("i", "İ").replace("ı", "I").upper()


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


def kelime(ekran, soylenen):
    """motor formati: EKRAN|soylenen_kelimeler (bosluk -> _)"""
    return f"{ekran}|{soylenen.replace(' ', '_')}"


def sayi(n):
    return kelime(str(n), okunus(n))


def ara(a, b):
    return kelime(f"{a}–{b}", f"{okunus(a)} ile {okunus(b)}")


KAV = kelime("KıyıdanAv", "Kıyıdan Av")
KAV_IN = kelime("KıyıdanAv'ın", "Kıyıdan Av'ın")
KAV_DA = kelime("KıyıdanAv'da", "Kıyıdan Av'da")


def takim_parca(takim):
    """'Spin · 30–60 g' -> ekran/okunus kelime ciftleri"""
    sonuc = []
    for p in (takim or "").replace("·", " · ").split():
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


def takim_sozu(takim):
    return " ".join(kelime(e, o) for e, o in takim_parca(takim))


# ------------------------------------------------------------------ tarihe bagli secim
def _tur(bolum, n, tur):
    sira = list(range(n))
    random.Random(4099 + bolum * 131 + tur * 7919).shuffle(sira)
    return sira


def sec(bolum, n, tarih, sabit=False):
    """sabit=True: hep ayni sira (kanca: ayni metin tam n gunde bir doner, araya giren gunlerde tekrar yok).
    Aksi halde n gunluk turlar: her turda her metin bir kez cikar, tur sirasi her bolumde ayri karisir
    (boylece bolumler birbirine kilitlenmez); turun ilk gunu bir onceki turun son gunuyle ayni olmaz."""
    if sabit:
        return _tur(bolum, n, 0)[tarih.toordinal() % n]
    tur, k = divmod(tarih.toordinal(), n)
    sira = _tur(bolum, n, tur)
    if n > 2 and sira[0] == _tur(bolum, n, tur - 1)[-1]:
        sira[0], sira[1] = sira[1], sira[0]
    return sira[k]


def ozet(veri):
    m = veri["meralar"][:3]
    bas = [aralik(x.get("buyuk")) for x in m]
    ey = min(range(len(m)), key=lambda i: bas[i][0])
    eu = max(range(len(m)), key=lambda i: bas[i][1])
    su = [x["su_c"] for x in m if isinstance(x.get("su_c"), (int, float))]
    return dict(
        m=m, bas=bas,
        en_kisa=bas[ey][0], ey=m[ey],
        eu=m[eu], eu_ara=bas[eu],
        yakin=bas[ey][0] <= 40, uzak=bas[ey][0] >= 60,
        ruzgar=max([x.get("ruzgar_kmh") or 0 for x in m] or [0]),
        dalga=max([x.get("dalga_m") or 0 for x in m] or [0]),
        su=round(sum(su) / len(su)) if su else None,
    )


# ------------------------------------------------------------------ 1 KANCA (aciliş: gercek atis videosu ustunde)
def kancalar(o):
    eu, (umn, umx) = o["eu"], o["eu_ara"]
    ey, kmn = o["ey"], o["en_kisa"]
    K = []
    # kullanicinin onerisi (17.12.2026)
    if o["uzak"]:
        K.append(dict(id="ne-kadar-uzak", metin="Ne kadar uzağa atman gerektiğini biliyor musun? Balık her zaman uzakta mı? Bugün öyle.",
                      ekran=[dict(m="NE KADAR UZAĞA?", y=430, boy=140, a="Ne"),
                             dict(m="BALIK HEP UZAKTA MI?", y=590, boy=120, renk="v", a="Balık"),
                             dict(m="BUGÜN EVET", tip="damga", a="Bugün")],
                      aciklama="Ne kadar uzağa atman gerektiğini biliyor musun? Bugün büyük balık açıkta."))
    else:
        K.append(dict(id="ne-kadar-uzak", metin="Ne kadar uzağa atman gerektiğini biliyor musun? Balık her zaman uzakta mı? Bugün değil.",
                      ekran=[dict(m="NE KADAR UZAĞA?", y=430, boy=140, a="Ne"),
                             dict(m="BALIK HEP UZAKTA MI?", y=590, boy=120, renk="v", a="Balık"),
                             dict(m="HAYIR!", tip="damga", a="Bugün")],
                      aciklama="Ne kadar uzağa atman gerektiğini biliyor musun? Balık her zaman uzakta değil."))
    if o["yakin"]:
        K.append(dict(id="en-uzaga", metin="Kurşunu en uzağa attın. Üç saat, tek vuruş yok. Oysa balık ayağının dibindeydi.",
                      ekran=[dict(m="EN UZAĞA ATTIN", y=430, boy=150, a="Kurşunu"),
                             dict(m="TEK VURUŞ YOK", y=590, boy=150, renk="v", a="tek"),
                             dict(m="BALIK DİBİNDEYDİ", y=790, boy=110, a="Oysa")],
                      aciklama="En uzağa attın, tek vuruş yok mu? Bugün balık sandığından yakın."))
    else:
        K.append(dict(id="en-uzaga", metin="Kurşunu attın, üç saat bekledin, tek vuruş yok. Çünkü balık attığın yerin çok ötesindeydi.",
                      ekran=[dict(m="ATTIN, BEKLEDİN", y=430, boy=150, a="Kurşunu"),
                             dict(m="TEK VURUŞ YOK", y=590, boy=150, renk="v", a="tek"),
                             dict(m="BALIK DAHA AÇIKTA", y=790, boy=110, a="Çünkü")],
                      aciklama="Attın, bekledin, tek vuruş yok mu? Bugün balık daha açıkta."))
    K.append(dict(id="herkes-uzaga", metin="Herkes en uzağa atmaya çalışıyor. Ama mesele uzaklık değil, doğru mesafe.",
                  ekran=[dict(m="HERKES UZAĞA ATIYOR", y=430, boy=130, a="Herkes"),
                         dict(m="MESELE UZAKLIK DEĞİL", y=590, boy=110, a="Ama"),
                         dict(m="DOĞRU MESAFE", tip="damga", a="doğru")],
                  aciklama="Herkes en uzağa atmaya çalışıyor. Mesele uzaklık değil, doğru mesafe."))
    K.append(dict(id="atis-yetiyor-mu", metin=f"Bugün {eu['mera']} merasında büyük balık {ara(umn, umx)} metrede. Senin atışın oraya yetiyor mu?",
                  ekran=[dict(m=f"{buyut(eu['mera'])}", y=400, boy=110, a="Bugün"),
                         dict(m=f"{umn}–{umx} METRE", y=580, boy=170, renk="v", a="büyük"),
                         dict(m="ATIŞIN YETİYOR MU?", y=780, boy=110, a="Senin")],
                  aciklama=f"Bugün {eu['mera']} merasında büyük balık {umn}–{umx} metrede. Senin atışın oraya yetiyor mu?"))
    K.append(dict(id="eli-bos", metin="Meraya gittin, saatlerce bekledin, eli boş döndün. Sorun şanssızlık değil, mesafe.",
                  ekran=[dict(m="ELİN BOŞ MU", y=430, boy=160, a="Meraya"),
                         dict(m="DÖNDÜN?", y=600, boy=160, renk="v", a="eli"),
                         dict(m="SORUN MESAFEDE", tip="damga", a="Sorun")],
                  aciklama="Meraya gittin, eli boş mu döndün? Sorun şanssızlık değil, mesafe."))
    K.append(dict(id="fark-mesafede", metin="Aynı merada yanındaki balık çekiyor, sen bekliyorsun. Fark kamışta değil, attığın mesafede.",
                  ekran=[dict(m="O ÇEKİYOR", y=430, boy=160, a="Aynı"),
                         dict(m="SEN BEKLİYORSUN", y=600, boy=140, renk="v", a="sen"),
                         dict(m="FARK MESAFEDE", tip="damga", a="Fark")],
                  aciklama="Aynı merada yanındaki balık çekiyor, sen bekliyorsun. Fark kamışta değil, mesafede."))
    K.append(dict(id="tahmin-etme", metin="Balık kaç metrede, gerçekten biliyor musun? Bugün tahmin etme, hesaplanmış mesafeye at.",
                  ekran=[dict(m="BALIK KAÇ METREDE?", y=430, boy=130, a="Balık"),
                         dict(m="TAHMİN ETME", y=600, boy=150, renk="v", a="tahmin"),
                         dict(m="HESAPLA, AT", y=790, boy=110, a="hesaplanmış")],
                  aciklama="Balık kaç metrede, gerçekten biliyor musun? Tahmin etme, hesaplanmış mesafeye at."))
    if o["yakin"]:
        K.append(dict(id="en-yakin", metin=f"Bugün büyük balık {ey['mera']} merasında sadece {sayi(kmn)} metreden başlıyor. Uzağa atıp kaçırma.",
                      ekran=[dict(m="BALIK YAKINDA", y=430, boy=150, a="Bugün"),
                             dict(m=f"{kmn} METRE", y=610, boy=190, renk="v", a="sadece"),
                             dict(m="UZAĞA ATIP KAÇIRMA", y=800, boy=100, a="Uzağa")],
                      aciklama=f"Bugün büyük balık {ey['mera']} merasında sadece {kmn} metreden başlıyor. Uzağa atıp kaçırma."))
    else:
        K.append(dict(id="en-yakin", metin=f"Bugün kısa atışla balık yok. En yakın büyük balık bile {sayi(kmn)} metrede.",
                      ekran=[dict(m="KISA ATIŞ", y=430, boy=160, a="Bugün"),
                             dict(m="BUGÜN İŞE YARAMAZ", y=590, boy=110, renk="v", a="balık"),
                             dict(m=f"EN YAKIN {kmn} m", y=790, boy=130, a="En")],
                      aciklama=f"Bugün kısa atışla balık yok: en yakın büyük balık bile {kmn} metrede."))
    return K


# ------------------------------------------------------------------ 2 KOPRU (uygulama + gunun meralari)
def kopruler(o):
    return [
        dict(id="tum-bilgiler", metin=f"Tüm bilgiler {KAV} uygulamasının Mera Bilgisi bölümünde. İşte bugünün en verimli üç merası.",
             ust="TÜM BİLGİLER", alt="MERA BİLGİSİ'NDE", a1="Tüm", a2="Mera", liste="İşte"),
        dict(id="her-sabah", metin=f"Bunu her sabah {KAV} hesaplıyor: rüzgâr, dalga ve deniz tabanına göre. İşte günün üç merası.",
             ust="HER SABAH", alt="HESAPLANIR", a1="Bunu", a2="rüzgâr", liste="İşte"),
        dict(id="cevap", metin=f"Cevap {KAV_IN} Mera Bilgisi bölümünde. Bugün öne çıkan üç merayı bir dakikadan kısa sürede anlatıyorum.",
             ust="CEVAP", alt="MERA BİLGİSİ'NDE", a1="Cevap", a2="Mera", liste="Bugün"),
        dict(id="kiyi-kesiti", metin=f"{KAV_DA} her meranın kıyı kesiti var: kaç metrede kaç metre derinlik. Bugünün en verimli üç merası şunlar.",
             ust="HER MERANIN", alt="KIYI KESİTİ", a1="KıyıdanAv'da", a2="kıyı", liste="Bugünün"),
        dict(id="olculdu", metin=f"Mesafeyi {KAV} senin için ölçtü. Mera Bilgisi bölümünden bugünün üç merası geliyor.",
             ust="MESAFE", alt="ÖLÇÜLDÜ", a1="Mesafeyi", a2="ölçtü", liste="Mera"),
    ]


# ------------------------------------------------------------------ 3 NEDEN
def nedenler(o):
    N = [
        dict(id="ruzgar-dalga-taban", baslik="MESAFEYİ NE BELİRLER?", a0="Rüzgâr",
             metin="Rüzgâr, dalga ve deniz tabanı, balığın kıyıya ne kadar yaklaşacağını belirler.",
             ogeler=[("RÜZGÂR", "kıyıya yem taşır", "Rüzgâr"), ("DALGA", "dibi bulandırır", "dalga"), ("TABAN", "balığın saklandığı yer", "deniz")]),
        dict(id="uc-sey", baslik="BALIĞI NE YAKLAŞTIRIR?", a0="Balığı",
             metin="Balığı kıyıya yaklaştıran üç şey var: rüzgârın taşıdığı yem, bulanık su ve şevin başladığı derinlik.",
             ogeler=[("YEM", "rüzgâr kıyıya taşır", "rüzgârın"), ("BULANIK SU", "balık saklanır", "bulanık"), ("ŞEV", "ilk derinleşme", "şevin")]),
    ]
    if o["su"] is not None:
        N.append(dict(id="su-sicakligi", baslik=f"SU BUGÜN {o['su']}°C", a0="Su",
                      metin=f"Su bugün {sayi(o['su'])} derece. Soğuk suda balık derine çekilir, ılık suda kıyıya yaklaşır.",
                      ogeler=[("SOĞUK SU", "balık derine çekilir", "Soğuk"), ("ILIK SU", "balık kıyıya yaklaşır", "ılık")]))
    m1 = o["m"][0]
    if m1.get("gece"):
        g1, g2 = aralik(m1["gece"])
        N.append(dict(id="gece", baslik="AKŞAM OLUNCA", a0="Akşam",
                      metin=f"Akşam olunca balık kıyıya yaklaşır. {m1['mera']} merasında gece mesafesi {ara(g1, g2)} metre.",
                      ogeler=[("BALIK YAKLAŞIR", "ışık azalınca kıyıya gelir", "balık"), (f"GECE {g1}–{g2} m", m1["mera"].lower(), "gece")]))
    while len(N) < 4:  # veri eksikse dongu uzunlugu sabit kalsin
        N.append(N[len(N) % 2])
    return N


# ------------------------------------------------------------------ 4 MERA CUMLELERI
SIRALAR = [["Bir", "İki", "Üç"], ["Birinci mera", "İkinci mera", "Üçüncü mera"],
           ["İlk durak", "Sıradaki", "Son mera"], ["Bir numara", "İki numara", "Üç numara"]]


def mera_metni(mm, i, kalip, sira):
    mn, mx = aralik(mm.get("buyuk"))
    k1, k2 = aralik(mm.get("kucuk"))
    o = SIRALAR[sira][i]
    takim = takim_sozu(mm.get("takim", ""))
    turler = [t for t in (mm.get("turler") or []) if t][:2]
    g = aralik(mm.get("gece")) if mm.get("gece") else None
    if kalip == 2 and len(turler) < 2:
        kalip = 0
    if kalip == 3 and not g:
        kalip = 1
    if kalip == 0:
        return f"{o}: {mm['mera']}. Büyük balık {ara(mn, mx)} metrede. Küçük balık {ara(k1, k2)} metrede. Takım: {takim}."
    if kalip == 1:
        return f"{o}: {mm['mera']}. Kurşunu {ara(mn, mx)} metreye at, büyük balık orada. Takım: {takim}."
    if kalip == 2:
        return (f"{o}: {mm['mera']}. Büyük balık {ara(mn, mx)} metrede; bugün "
                f"{kelime(turler[0], turler[0].lower())} ve {kelime(turler[1], turler[1].lower())} var. Takım: {takim}.")
    return f"{o}: {mm['mera']}. Gündüz {ara(mn, mx)} metre, gece {ara(g[0], g[1])} metreye yaklaşır. Takım: {takim}."


# ------------------------------------------------------------------ 5 IPUCU (bir dogru, bir yanlis)
def ipuclari(o):
    dogru = [
        dict(id="ruzgar", kosul=o["ruzgar"] >= 12, b="RÜZGÂR YÜZÜNE", a="KURŞUNU AĞIRLAŞTIR",
             metin="rüzgâr yüzüne esiyorsa kurşunu bir boy ağırlaştır.", ab="rüzgâr", aa="kurşunu", ac="✅ Rüzgâr yüzüne esiyorsa kurşunu bir boy ağırlaştır."),
        dict(id="carsaf", kosul=o["dalga"] <= .2, b="DENİZ ÇARŞAF", a="HAFİF TAKIM DENE",
             metin="deniz çarşaf gibiyse hafif takım ve ince misina dene.", ab="deniz", aa="hafif", ac="✅ Deniz çarşaf gibiyse hafif takım ve ince misina dene."),
        dict(id="soguk-su", kosul=o["su"] is not None and o["su"] <= 13, b="SU SOĞUK", a="YEMİ YAVAŞ OYNAT",
             metin="su soğuksa yemi dipte yavaş oynat.", ab="su", aa="yemi", ac="✅ Su soğuksa yemi dipte yavaş oynat."),
        dict(id="safak", kosul=True, b="ŞAFAK VE AKŞAM", a="EN VERİMLİ SAATLER",
             metin="gün doğumu ve gün batımı en verimli saatler.", ab="gün", aa="en", ac="✅ Gün doğumu ve gün batımı en verimli saatler."),
        dict(id="sev", kosul=True, b="ŞEVİ BUL", a="TAKIMI ORAYA AT",
             metin="derinliğin aniden arttığı şevi bul, takımını oraya at.", ab="derinliğin", aa="takımını", ac="✅ Derinliğin aniden arttığı şevi bul, takımını oraya at."),
    ]
    yanlis = [
        dict(id="dalga", kosul=o["dalga"] >= .6, b="DALGA SERTSE", a="KAYAYA ÇIKMA",
             metin="Dalga sertse kayaya çıkma.", ab="Dalga", aa="kayaya", ac="❌ Dalga sertse kayaya çıkma."),
        dict(id="boy", kosul=True, b="BOYU KÜÇÜKSE", a="DENİZE BIRAK",
             metin="Yasal boyun altındaki balığı denize geri bırak.", ab="Yasal", aa="denize", ac="❌ Yasal boyun altındaki balığı tutma, denize geri bırak."),
        dict(id="islak-kaya", kosul=True, b="ISLAK KAYADA", a="ACELE ETME",
             metin="Islak kayada acele etme, kaymaz ayakkabı giy.", ab="Islak", aa="acele", ac="❌ Islak kayada acele etme, kaymaz ayakkabı giy."),
        dict(id="israr", kosul=True, b="VURUŞ YOKSA", a="ISRAR ETME",
             metin="Yarım saat vuruş yoksa aynı yere ısrar etme, mesafeyi değiştir.", ab="Yarım", aa="aynı", ac="❌ Yarım saat vuruş yoksa aynı yere ısrar etme, mesafeyi değiştir."),
    ]
    return [x for x in dogru if x["kosul"]], [x for x in yanlis if x["kosul"]]


ONSOZ = [("SON KONTROL", "Son kontrol:"), ("ÇIKMADAN ÖNCE", "Çıkmadan önce:"), ("UNUTMA", "Unutma:"), ("İKİ İPUCU", "İki ipucu:")]


# ------------------------------------------------------------------ 6 KAYDET / 7 SORU
KAYDETLER = [
    dict(id="kaydet", metin=f"Kaydet, sabah lazım olur. Kendi meranı ücretsiz {KAV} uygulamasında gör.",
         s1=("KAYDET", "Kaydet"), s2=("SABAH LAZIM OLUR", "sabah"), kutu=("KENDİ MERANI GÖR", "Kendi"),
         ac="📌 Kaydet, sabah lazım olur."),
    dict(id="gonder", metin=f"Balıkçı arkadaşına gönder. Onun merası da {KAV_DA} var, uygulama ücretsiz.",
         s1=("GÖNDER", "Balıkçı"), s2=("BALIKÇI ARKADAŞINA", "arkadaşına"), kutu=("ONUN MERASI DA VAR", "Onun"),
         ac="📤 Balıkçı arkadaşına gönder, onun merası da uygulamada var."),
    dict(id="haritadan", metin=f"Meran listede yok mu? {KAV_DA} haritadan noktanı seç, mesafeyi anında gör.",
         s1=("MERAN YOK MU?", "Meran"), s2=("HARİTADAN SEÇ", "haritadan"), kutu=("MESAFEYİ ANINDA GÖR", "mesafeyi"),
         ac="🗺️ Meran listede yok mu? Uygulamada haritadan noktanı seç, mesafeyi anında gör."),
    dict(id="uye-ol", metin=f"Üye ol, tüm meraları keşfet. {KAV} ücretsiz; Google Play ve App Store'da.",
         s1=("ÜYE OL", "Üye"), s2=("MERALARI KEŞFET", "tüm"), kutu=("GOOGLE PLAY · APP STORE", "Google"),
         ac="🔓 Üye ol, tüm meraları keşfet."),
]
SORULAR = [
    dict(id="sonraki-konu", metin="Bir sonraki konu ne olsun? Yorumlara yaz.", s1="BİR SONRAKİ KONU", s2="NE OLSUN?", a2="ne",
         ac="Bir sonraki konu ne olsun? Yorumlara yaz 👇"),
    dict(id="senin-meran", metin="Senin meran hangisi? Yorumlara yaz.", s1="SENİN MERAN", s2="HANGİSİ?", a2="hangisi",
         ac="Senin meran hangisi? Yorumlara yaz 👇"),
    dict(id="kac-metre", metin="Sen en son kaç metreye attın? Yorumlara yaz.", s1="SEN KAÇ METREYE", s2="ATTIN?", a2="attın",
         ac="Sen en son kaç metreye attın? Yorumlara yaz 👇"),
    dict(id="hangi-mera", metin="Yarın hangi mera listede olsun? Yorumlara yaz.", s1="YARIN HANGİ MERA", s2="LİSTEDE OLSUN?", a2="listede",
         ac="Yarın hangi mera listede olsun? Yorumlara yaz 👇"),
]


# ------------------------------------------------------------------ gunun senaryosu
def senaryo(veri, tarih):
    o = ozet(veri)
    K = kancalar(o)
    kanca = K[sec(1, len(K), tarih, sabit=True)]
    B = kopruler(o)
    kopru = B[sec(2, len(B), tarih)]
    N = nedenler(o)
    neden = N[sec(3, len(N), tarih)]
    kalip0, sira = sec(4, 4, tarih), sec(5, 4, tarih)
    mera = [mera_metni(mm, i, (kalip0 + i) % 4, sira) for i, mm in enumerate(o["m"])]
    dogru, yanlis = ipuclari(o)
    ip_d = dogru[tarih.toordinal() % len(dogru)]
    yz = [y for y in yanlis if y["id"] == "dalga"] if o["dalga"] >= .8 else yanlis  # sert dalgada kaya uyarisi sart
    ip_y = yz[(tarih.toordinal() // 2) % len(yz)]
    onsoz = ONSOZ[sec(6, len(ONSOZ), tarih)]
    kaydet = KAYDETLER[sec(7, len(KAYDETLER), tarih)]
    soru = SORULAR[sec(8, len(SORULAR), tarih)]
    secim = dict(kanca=kanca["id"], kopru=kopru["id"], neden=neden["id"], mera=f"kalip{kalip0}/sira{sira}",
                 ipucu=f"{ip_d['id']}+{ip_y['id']}", onsoz=onsoz[0], kaydet=kaydet["id"], soru=soru["id"])
    return dict(o=o, kanca=kanca, kopru=kopru, neden=neden, mera=mera, ip_d=ip_d, ip_y=ip_y, onsoz=onsoz,
                kaydet=kaydet, soru=soru, secim=secim)
