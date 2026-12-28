#!/usr/bin/env bash
# "Bugün balık kaç metrede?" günlük Reels: kareleri üretir ve Instagram'a uygun MP4'e çevirir.
#   tool/gunluk_reels.sh [çıktı klasörü]
# Gerekenler: flutter, ffmpeg, Barlow yazı tipleri (GUNLUK_REELS_FONT klasöründe; yoksa indirilir).
# Çıktı: <klasör>/gunluk_reels.mp4 (1080x1920, H.264 + sessiz AAC, 30 fps), aciklama.txt, veri.json, secilen.json
set -euo pipefail
CIKTI="${1:-build/gunluk_reels}"
FONT="${GUNLUK_REELS_FONT:-build/gunluk_reels_font}"
mkdir -p "$FONT"
for f in barlowcondensed/BarlowCondensed-ExtraBold barlowcondensed/BarlowCondensed-Bold barlow/Barlow-SemiBold barlow/Barlow-Medium; do
  [ -f "$FONT/$(basename $f).ttf" ] || curl -fsSL -o "$FONT/$(basename $f).ttf" "https://raw.githubusercontent.com/google/fonts/main/ofl/$f.ttf"
done
[ -f "$FONT/NotoColorEmoji.ttf" ] || curl -fsSL -o "$FONT/NotoColorEmoji.ttf" "https://raw.githubusercontent.com/googlefonts/noto-emoji/main/fonts/NotoColorEmoji.ttf" || true

rm -rf "$CIKTI" && mkdir -p "$CIKTI"
export FLUTTER_ROOT="${FLUTTER_ROOT:-$(dirname "$(dirname "$(command -v flutter)")")}"
GUNLUK_REELS=1 GUNLUK_REELS_CIKTI="$CIKTI" GUNLUK_REELS_FONT="$FONT" flutter test test/gunluk_reels_test.dart

# Müzik (tool/muzik/*.mp3, telifsiz): parçalar sırayla döner (art arda iki gün aynı parça çalmaz),
# parçanın başlangıç saniyesi tarihe göre değişir; başta 0,5 sn açılış, sonda 1,5 sn kısılma.
SURE=$(cat "$CIKTI/sure.txt")
mapfile -t MUZIKLER < <(ls tool/muzik/*.mp3 2>/dev/null | sort)
if [ "${#MUZIKLER[@]}" -gt 0 ]; then
  GUN=$((10#$(date +%j)))
  MUZIK="${MUZIKLER[$((GUN % ${#MUZIKLER[@]}))]}"
  MSURE=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$MUZIK" | cut -d. -f1)
  ARALIK=$(( MSURE - ${SURE%.*} - 15 )); [ "$ARALIK" -lt 1 ] && ARALIK=1
  BAS=$(( 5 + ($(date +%Y%m%d) % ARALIK) ))
  KIS=$(awk -v s="$SURE" 'BEGIN{printf "%.2f", s-1.5}')
  echo "müzik: $MUZIK, başlangıç ${BAS}. sn"
  basename "$MUZIK" > "$CIKTI/muzik.txt"
  ffmpeg -loglevel error -y -framerate 30 -i "$CIKTI/kare_%04d.png" -ss "$BAS" -i "$MUZIK" \
    -filter_complex "[1:a]atrim=0:${SURE},asetpts=PTS-STARTPTS,afade=t=in:d=0.5,afade=t=out:st=${KIS}:d=1.5,volume=0.8[a]" \
    -map 0:v -map "[a]" -shortest \
    -c:v libx264 -profile:v high -pix_fmt yuv420p -crf 20 -preset medium -r 30 \
    -c:a aac -b:a 160k -ar 44100 -movflags +faststart "$CIKTI/gunluk_reels.mp4"
else
  ffmpeg -loglevel error -y -framerate 30 -i "$CIKTI/kare_%04d.png" \
    -f lavfi -i anullsrc=channel_layout=stereo:sample_rate=44100 -shortest \
    -c:v libx264 -profile:v high -pix_fmt yuv420p -crf 20 -preset medium -r 30 \
    -c:a aac -b:a 128k -movflags +faststart "$CIKTI/gunluk_reels.mp4"
fi
rm -f "$CIKTI"/kare_*.png

# 14.12.2026 yeni biçim (tool/gunluk_reels_v2): seslendirmeli (Ahmet), her sahne farklı renk paleti, açılışta gerçek atış
# videosu, kelime kelime altyazı, müziksiz; ayrıca kapak.jpg ve yeni açıklama. Herhangi bir adım hata verirse (ör. edge-tts
# erişilemezse) yukarıdaki eski biçim video olduğu gibi gönderilir, gün boş geçmez. Kapatmak için GUNLUK_REELS_V2=0.
V2=tool/gunluk_reels_v2
if [ "${GUNLUK_REELS_V2:-1}" = "1" ]; then
  TARIH=$(date +%F)
  rm -rf "$CIKTI/v2" && mkdir -p "$CIKTI/v2"
  # 26.12.2026 kısa hikâyeli biçim (kisa.py, ~23 sn) asıl biçimdir; hata verirse ya da GUNLUK_REELS_KISA=0 ise uzun biçim (gunluk_v2.py) üretilir.
  # Açılış videosu: Cumartesi atis2.mp4, Çarşamba ve diğer günler atis.mp4. Öbür videolu sürüm gunluk_reels_b.mp4 olarak ayrıca gönderilir (panelde seçenek).
  KLIP=atis; KLIP_B=atis2
  if [ "$(date +%u)" = 6 ]; then KLIP=atis2; KLIP_B=atis; fi
  uret_v2() {  # $1 betik, $2 açılış videosu, $3 çıktı
    python3 "$V2/$1" "$CIKTI/secilen.json" "$CIKTI/v2/$3" --tarih "$TARIH" --font "$FONT" \
      --logo "$V2/logo.jpg" --arkaplan "$V2/$2.mp4" --aciklama "$CIKTI/v2/aciklama.txt"
  }
  if { { [ "${GUNLUK_REELS_KISA:-1}" = "1" ] && uret_v2 kisa.py "$KLIP" gunluk_reels.mp4; } || { echo "::notice::Uzun biçim üretiliyor (kısa biçim kapalı ya da üretilemedi)."; uret_v2 gunluk_v2.py "$KLIP" gunluk_reels.mp4; }; } \
     && python3 "$V2/kapak.py" "$CIKTI/secilen.json" --tarih "$TARIH" --font "$FONT" --cikti "$CIKTI/v2/kapak.jpg" \
     && [ "$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$CIKTI/v2/gunluk_reels.mp4" | cut -d. -f1)" -ge 15 ] \
     && [ -s "$CIKTI/v2/aciklama.txt" ]; then
    mv "$CIKTI/gunluk_reels.mp4" "$CIKTI/eski_bicim.mp4"; cp "$CIKTI/aciklama.txt" "$CIKTI/eski_aciklama.txt"
    mv "$CIKTI/v2/gunluk_reels.mp4" "$CIKTI/gunluk_reels.mp4"
    mv "$CIKTI/v2/aciklama.txt" "$CIKTI/aciklama.txt"
    mv "$CIKTI/v2/kapak.jpg" "$CIKTI/kapak.jpg"
    rm -f "$CIKTI/muzik.txt"  # yeni biçim seslendirmeli: üstüne müzik eklenmez
    echo "yeni biçim kullanıldı: $KLIP"; echo "$KLIP" > "$CIKTI/klip.txt"
    if [ "${GUNLUK_REELS_KISA:-1}" = "1" ] && uret_v2 kisa.py "$KLIP_B" gunluk_reels_b.mp4; then
      mv "$CIKTI/v2/gunluk_reels_b.mp4" "$CIKTI/gunluk_reels_b.mp4"; echo "$KLIP_B" > "$CIKTI/klip_b.txt"
      echo "ikinci sürüm hazır: $KLIP_B"
    else
      echo "::warning::İkinci sürüm ($KLIP_B) üretilemedi; yalnız ilk video gönderilecek."
    fi
  else
    echo "::warning::Yeni biçim üretilemedi; eski biçim video gönderiliyor."
  fi
  # 29.12.2026 gece videosu (gece.py: çizimler + gündüz/gece mesafesi): panelde ayrı seçenek, otomatik paylaşılmaz. Üretilemezse
  # günün videosu etkilenmez. Kapatmak için GUNLUK_REELS_GECE=0.
  if [ "${GUNLUK_REELS_GECE:-1}" = "1" ]; then
    if python3 "$V2/gece.py" "$CIKTI/secilen.json" "$CIKTI/v2/gece.mp4" --tarih "$TARIH" --font "$FONT" --logo "$V2/logo.jpg" \
         --aciklama "$CIKTI/v2/gece_aciklama.txt" --kapak "$CIKTI/v2/gece_kapak.jpg" \
       && [ "$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$CIKTI/v2/gece.mp4" | cut -d. -f1)" -ge 15 ]; then
      mv "$CIKTI/v2/gece.mp4" "$CIKTI/v2/gece_aciklama.txt" "$CIKTI/v2/gece_kapak.jpg" "$CIKTI/"
      echo "gece videosu hazır"
    else
      echo "::warning::Gece videosu üretilemedi; yalnız günün videosu gönderilecek."
    fi
  fi
  rm -rf "$CIKTI/v2"
fi
ls -la "$CIKTI"
