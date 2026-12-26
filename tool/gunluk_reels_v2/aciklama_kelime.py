"""Instagram açıklamasının anahtar kelimeli bölümleri (27.12.2026): KıyıdanAv uygulaması + Kiyidanav.com.
Kelimeler Search Console'daki gerçek aramalardan ve mağaza metinlerinden. Metin her gün döner; etiket en çok 5."""
import re

UYGULAMA = [
    "Balık kaç metrede, rüzgâr ve dalga nasıl, hangi olta takımı uygun? Kendi meranın canlı mera raporu KıyıdanAv mobil uygulamasında.",
    "Kıyıdan balık avına çıkmadan önce balık durumuna bak: av puanı, rüzgâr, dalga, su sıcaklığı ve atış mesafesi KıyıdanAv mobil uygulamasında.",
    "Balık avında rüzgâr hızı kaç olmalı, bugün hangi mera uygun? Balık avı tahmini ve mera bilgisi KıyıdanAv mobil uygulamasında.",
    "Meranı haritadan seç; balık avı tahminini, en iyi saatleri ve olta takımı önerisini KıyıdanAv mobil uygulamasında gör.",
]
SITE = [
    "{t}, olta kamışı, olta makinesi, misina ve suni yem: kıyıdan balık avı malzemeleri Kiyidanav.com'da.",
    "Meraya uygun {tk}, spin ve LRF kamışı, olta makinesi ve balık av malzemeleri için: Kiyidanav.com",
    "Hazır olta takımları, {tk}, olta makinesi, ip misina ve maket balık: online balık av malzemeleri mağazası Kiyidanav.com",
    "Balıkçılık malzemeleri tek adreste: {tk}, olta kamışı, olta makinesi, misina ve olta tripodu Kiyidanav.com'da.",
]


def takim_adi(meralar):
    """En çok önerilen takım: surf / spin / LRF olta takımı."""
    say = {"surf olta takımı": 0, "spin olta takımı": 0, "LRF olta takımı": 0}
    for m in meralar:
        t = (m.get("takim") or "").lower()
        for k in say:
            say[k] += k.split()[0].lower() in t
    return max(say, key=say.get)


def il_listesi(meralar):
    return list(dict.fromkeys(m["il"] for m in meralar if m.get("il")))


def baslik(gun_ay):
    return f"🎣 Bugün balık kaç metrede? Kıyıdan balık avı için günün meraları ({gun_ay})"


def durum(meralar):
    iller = il_listesi(meralar)
    return f"📍 {(', '.join(iller[:-1]) + ' ve ' + iller[-1]) if len(iller) > 1 else iller[0]} balık durumu:" if iller else "📍 Bugünün balık durumu:"


def bolum(meralar, tarih):
    n, t = tarih.toordinal(), takim_adi(meralar)
    return ["📲 " + UYGULAMA[n % len(UYGULAMA)], "Ücretsiz indir (Google Play · App Store): kiyidanav.com/uygulama · link profilde", "",
            "🛒 " + SITE[(n // len(UYGULAMA) + n) % len(SITE)].format(t=t[0].upper() + t[1:], tk=t)]


def etiketler(meralar):
    # Instagram bir gönderide en çok 5 etiket kabul ediyor
    e = ["#kıyıdanav", "#balıkavı", "#" + takim_adi(meralar).replace(" ", "").lower().replace("lrfoltatakımı", "lrf").replace("surfoltatakımı", "surfcasting").replace("spinoltatakımı", "spin")]
    for il in il_listesi(meralar):
        x = "#" + re.sub(r"[^\wçğıöşü]", "", il.replace("İ", "i").replace("I", "ı").lower())
        if len(x) > 2 and x not in e:
            e.append(x)
    return " ".join(e[:5])
