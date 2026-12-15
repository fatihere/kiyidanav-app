"""Flutter'ın oluşturduğu Android iskeletini KıyıdanAv için ayarlar.

- Google Play: targetSdk/compileSdk 36 (31 Ağustos 2026 zorunluluğu)
- Bildirim paketi için Java kütüphane desugaring
- Kalıcı anahtarla imza (KS_FILE / KS_PASS ortam değişkenleri varsa)
- Manifest: izinler, uygulama adı, yedekleme kapalı, şifresiz trafik yasak
Beklenen bir yer bulunamazsa hata verir (sessizce yanlış derleme olmasın).
"""
import re
import sys
from pathlib import Path

APP = Path('android/app')

# R8: eklentilerin Kotlin/JNI tarafı ad değiştirmeden ve silinmeden kalsın
PROGUARD = """# KıyıdanAv — tool/android_patch.py üretir
-keep class io.flutter.plugins.sharedpreferences.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class dev.flutter.pigeon.** { *; }
-keep class com.github.dart_lang.jni.** { *; }
-keep class kotlin.coroutines.Continuation { *; }
-keepattributes Signature, *Annotation*, InnerClasses, EnclosingMethod
-dontwarn io.flutter.embedding.**
"""


def fail(msg):
    print('HATA:', msg)
    sys.exit(1)


def patch_gradle():
    kts = APP / 'build.gradle.kts'
    if not kts.exists():
        fail('android/app/build.gradle.kts bulunamadı')
    s = kts.read_text()

    s, n = re.subn(r'compileSdk\s*=\s*[^\n]+', 'compileSdk = 36', s, count=1)
    if n != 1:
        fail('compileSdk satırı yok')
    s, n = re.subn(r'targetSdk\s*=\s*[^\n]+', 'targetSdk = 36', s, count=1)
    if n != 1:
        fail('targetSdk satırı yok')

    if 'isCoreLibraryDesugaringEnabled' not in s:
        s, n = re.subn(r'compileOptions\s*\{', 'compileOptions {\n        isCoreLibraryDesugaringEnabled = true', s, count=1)
        if n != 1:
            fail('compileOptions bloğu yok')

    # Kalıcı imza: anahtar varsa release, yoksa debug
    if 'signingConfigs {' not in s:
        block = '''    signingConfigs {
        create("release") {
            val ks = System.getenv("KS_FILE")
            if (ks != null && ks.isNotEmpty()) {
                storeFile = file(ks)
                storePassword = System.getenv("KS_PASS")
                keyAlias = "kiyidanav"
                keyPassword = System.getenv("KS_PASS")
            }
        }
    }

    buildTypes {'''
        s, n = re.subn(r'    buildTypes\s*\{', block, s, count=1)
        if n != 1:
            fail('buildTypes bloğu yok')
    n = 1 if 'signingConfigs.getByName("release") else' in s else 0
    if n == 0:
      s, n = re.subn(
        r'signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)',
        'signingConfig = if ((System.getenv("KS_FILE") ?: "").isNotEmpty()) '
        'signingConfigs.getByName("release") else signingConfigs.getByName("debug")',
        s, count=1)
    if n != 1:
        fail('release signingConfig satırı yok')

    # 1.13.0: R8 küçültmesi eklentilerin JNI/Pigeon sınıflarını silmesin (shared_preferences çöküyordu)
    if 'proguard-rules.pro' not in s:
        s, n = re.subn(r'(signingConfig = if \(\(System\.getenv\("KS_FILE"\)[^\n]*\n)',
                       r'\1            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")\n',
                       s, count=1)
        if n != 1:
            fail('release bloğuna proguard kuralları eklenemedi')
    (APP / 'proguard-rules.pro').write_text(PROGUARD)

    # Firebase: google-services eklentisi (uygulama modülü)
    if 'com.google.gms.google-services' not in s:
        s, n = re.subn(r'(id\("com\.android\.application"\)[^\n]*\n)', r'\1    id("com.google.gms.google-services")\n', s, count=1)
        if n != 1:
            fail('app plugins bloğunda com.android.application yok')

    if 'desugar_jdk_libs' not in s:
        s += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
    kts.write_text(s)
    print(s)


def patch_settings():
    st = Path('android/settings.gradle.kts')
    if not st.exists():
        fail('android/settings.gradle.kts bulunamadı')
    s = st.read_text()
    if 'com.google.gms.google-services' not in s:
        s, n = re.subn(r'(id\("dev\.flutter\.flutter-plugin-loader"\)[^\n]*\n)',
                       r'\1    id("com.google.gms.google-services") version "4.4.2" apply false\n', s, count=1)
        if n != 1:
            fail('settings.gradle.kts plugins bloğu bulunamadı')
    st.write_text(s)
    print(s)
    if not (APP / 'google-services.json').exists():
        fail('android/app/google-services.json yok (Firebase ayarı)')


def patch_manifest():
    m = APP / 'src/main/AndroidManifest.xml'
    s = m.read_text()
    # Konum: yalnızca yaklaşık (en yakın merayı seçmek için, telefonda kalır)
    perms = ['android.permission.INTERNET', 'android.permission.POST_NOTIFICATIONS',
             'android.permission.ACCESS_COARSE_LOCATION']
    for p in perms:
        if p not in s:
            s = s.replace('<application', f'<uses-permission android:name="{p}"/>\n    <application', 1)
    # Konum izni Play'de "konum donanımı zorunlu" sayılmasın (GPS'siz tabletler de kurabilsin)
    for f in ['android.hardware.location', 'android.hardware.location.network', 'android.hardware.location.gps']:
        tag = f'<uses-feature android:name="{f}" android:required="false"/>'
        if tag not in s:
            s = s.replace('<application', tag + '\n    <application', 1)
    # Kullanılmayan ön plan hizmeti izinleri (WorkManager ekliyor) kaldırılsın:
    # Play Console bunlar varsa ayrıca beyan formu ister.
    if 'xmlns:tools' not in s:
        s = s.replace('<manifest ', '<manifest xmlns:tools="http://schemas.android.com/tools" ', 1)
    for p in ['android.permission.FOREGROUND_SERVICE', 'android.permission.FOREGROUND_SERVICE_SHORT_SERVICE']:
        tag = f'<uses-permission android:name="{p}" tools:node="remove"/>'
        if tag not in s:
            s = s.replace('<application', tag + '\n    <application', 1)
    # Firebase bildirimleri: KıyıdanAv simgesi, rengi ve kanalı
    if 'default_notification_icon' not in s:
        meta = ('        <meta-data android:name="com.google.firebase.messaging.default_notification_icon" android:resource="@drawable/ic_stat_notify"/>\n'
                '        <meta-data android:name="com.google.firebase.messaging.default_notification_color" android:resource="@color/bildirim_rengi"/>\n'
                '        <meta-data android:name="com.google.firebase.messaging.default_notification_channel_id" android:value="kiyidanav_kalama"/>\n'
                '        <service android:name="com.baseflow.geolocator.GeolocatorLocationService" tools:node="remove"/>\n'
                '    </application>')
        s = s.replace('    </application>', meta, 1) if '    </application>' in s else s.replace('</application>', meta, 1)
    # 1.14.0: Kıyıdabiri sesli karşılama — Android 11+ metin okuma motoruna erişim (paket görünürlüğü)
    tts = '<action android:name="android.intent.action.TTS_SERVICE"/>'
    if tts not in s:
        q = ('    <queries>\n        <intent>\n            ' + tts +
             '\n        </intent>\n    </queries>\n</manifest>')
        s = s.replace('</manifest>', q, 1)
    s, n = re.subn(r'android:label="[^"]*"',
                   'android:label="KıyıdanAv" android:allowBackup="false" android:usesCleartextTraffic="false"',
                   s, count=1)
    if n != 1:
        fail('manifest android:label yok')
    m.write_text(s)
    print(s)


def kalama_kisalt(src, hedef, n, ios=False):
    """kalama sesinin ilk n saniyesi, sonu yumuşak kısılarak (ffmpeg derleme makinesinde kurulu)"""
    import subprocess
    d = min(0.35, n * 0.3)
    kod = ['-c:a', 'adpcm_ima_qt', '-ar', '22050', '-ac', '1', '-f', 'caf'] if ios else \
        ['-c:a', 'libvorbis', '-q:a', '4', '-ar', '24000', '-ac', '1']
    r = subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', str(src), '-t', str(n),
                        '-af', f'afade=t=out:st={round(n - d, 2)}:d={d}'] + kod + [str(hedef)])
    if r.returncode != 0 or not Path(hedef).exists():
        fail(f'kalama sesi {n} sn üretilemedi')


def patch_sound():
    """Bildirim sesi: olta makinesi kalama sesi (res/raw/kalama.ogg) + küçültmede silinmesin"""
    import shutil
    raw = APP / 'src/main/res/raw'
    raw.mkdir(parents=True, exist_ok=True)
    src = Path('tool/android/kalama.ogg')
    if not src.exists():
        fail('tool/android/kalama.ogg yok (bildirim sesi)')
    shutil.copy(src, raw / 'kalama.ogg')
    # 1.13.0: panelden seçilen süre (1–10 sn) için kısaltılmış sesler: kalama_1 … kalama_10
    keep = ['@raw/kalama']
    for n in range(1, 11):
        kalama_kisalt(src, raw / f'kalama_{n}.ogg', n)
        keep.append(f'@raw/kalama_{n}')
    (raw / 'keep.xml').write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<resources xmlns:tools="http://schemas.android.com/tools" tools:keep="' + ','.join(keep) + '"/>\n')
    print('bildirim sesleri eklendi:', ', '.join(keep))


def patch_deeplink():
    """1.22.1: Etkinlik katılım linki — kiyidanav://etkinlik/ID uygulamayı açar (app_links dinler).
    Flutter'ın kendi derin bağlantısı kapatılır: açık kalırsa URI yolu Navigator'a rota diye itilir ("/12" → hata).
    Ana ekran kartının LAUNCH filtresine dokunulmaz."""
    m = APP / 'src/main/AndroidManifest.xml'
    s = m.read_text()
    if 'android:host="etkinlik"' not in s:
        f = ('    <intent-filter>\n'
             '                <action android:name="android.intent.action.VIEW"/>\n'
             '                <category android:name="android.intent.category.DEFAULT"/>\n'
             '                <category android:name="android.intent.category.BROWSABLE"/>\n'
             '                <data android:scheme="kiyidanav" android:host="etkinlik"/>\n'
             '            </intent-filter>\n'
             '            <meta-data android:name="flutter_deeplinking_enabled" android:value="false"/>\n'
             '        </activity>')
        if s.count('</activity>') < 1:
            fail('manifest\'te activity yok')
        s = s.replace('</activity>', f, 1)
    m.write_text(s)
    print('etkinlik derin bağlantısı eklendi')


def patch_widget():
    """Ana ekran kartı (Mera Bilgisi widget'ı): yerel sağlayıcı, görünüm ve manifest kaydı"""
    import shutil
    src = Path('tool/android/widget')
    if not src.exists():
        fail('tool/android/widget yok (ana ekran kartı)')
    kt = APP / 'src/main/kotlin/com/kiyidanav/kiyidanav'
    if not (kt / 'MainActivity.kt').exists():
        fail('MainActivity.kt beklenen yerde değil: ' + str(kt))
    res = APP / 'src/main/res'
    for d in ['layout', 'xml', 'drawable', 'values']:
        (res / d).mkdir(parents=True, exist_ok=True)
    shutil.copy(src / 'MeraWidgetProvider.kt', kt / 'MeraWidgetProvider.kt')
    shutil.copy(src / 'mera_widget.xml', res / 'layout/mera_widget.xml')
    shutil.copy(src / 'mera_widget_info.xml', res / 'xml/mera_widget_info.xml')
    shutil.copy(src / 'mera_widget_zemin.xml', res / 'drawable/mera_widget_zemin.xml')
    shutil.copy(src / 'mera_widget_strings.xml', res / 'values/mera_widget_strings.xml')

    m = APP / 'src/main/AndroidManifest.xml'
    s = m.read_text()
    if 'MeraWidgetProvider' not in s:
        receiver = (
            '        <receiver android:name=".MeraWidgetProvider" android:exported="true" android:label="@string/mera_widget_adi">\n'
            '            <intent-filter>\n'
            '                <action android:name="android.appwidget.action.APPWIDGET_UPDATE"/>\n'
            '            </intent-filter>\n'
            '            <meta-data android:name="android.appwidget.provider" android:resource="@xml/mera_widget_info"/>\n'
            '        </receiver>\n'
            '    </application>')
        if '    </application>' in s:
            s = s.replace('    </application>', receiver, 1)
        else:
            s = s.replace('</application>', receiver, 1)
    # Karta dokunulunca uygulama Mera Bilgisi'nde açılsın
    launch = '<action android:name="es.antonborri.home_widget.action.LAUNCH"/>'
    if launch not in s:
        n = s.count('</activity>')
        if n < 1:
            fail('manifest\'te activity yok')
        s = s.replace('</activity>', '    <intent-filter>\n                ' + launch +
                      '\n            </intent-filter>\n        </activity>', 1)
    m.write_text(s)
    print('ana ekran kartı eklendi')


if __name__ == '__main__':
    patch_gradle()
    patch_settings()
    patch_manifest()
    patch_sound()
    patch_widget()
    patch_deeplink()
