# Fiske

[English](README.md)

MacBook trackpad'ine özel hareketler ekleyen menü çubuğu uygulaması. macOS 14 veya üstü gerekir.

| Hareket | Sonuç |
|---|---|
| 3 parmak hızlıca sağa / sola | İmlecin altındaki pencere ekranın sağ / sol yarısına geçer |
| 3 parmak hızlıca aşağı | İmlecin altındaki pencereyi Dock'a küçültür (Cmd+M gibi) |
| 3 parmak hızlıca yukarı | Son küçültülen pencereyi geri açar |
| 3 parmak tap | İmlecin altındaki pencere masaüstünü doldurur; tekrar yapınca eski boyutuna döner |
| 3 parmağı koy, 0,25 sn beklet, kaydır, kaldır | Alan seçer, ekran görüntüsünü alır |
| 1 parmak sağ kenarda yukarı / aşağı | Parlaklık |
| 1 parmak sol kenarda yukarı / aşağı | Ses |
| 1 parmak üst kenarda sağa / sola | Oynayan videoyu ileri / geri sarar (ok tuşlarıyla) |
| 4 parmak sağa / sola | Masaüstü değiştirir (macOS'in kendi hareketi) |

Seçimin bir köşesi imlecin olduğu yerdir. Vazgeçmek için parmaklarını kaydırmadan kaldır
ya da 4. parmağını koy. Görüntü panoya kopyalanır ve `Resimler/Fiske` klasörüne kaydedilir.

## Kurulum

1. Komut satırı araçları yoksa: `xcode-select --install`
2. Bu klasörde: `bash build.sh` (Uygulamalar klasörüne kurar ve açar)
3. System Settings > Privacy & Security altında iki izin ver:
   - **System & App Protection Override** (macOS 27.0-27.2: Device Control and Data Access,
     26 ve öncesi: Accessibility). 27.3'te **+** ile ekle ve tüm Mac'i kontrol seçeneğini seç.
   - **Screen & System Audio Recording**
4. Uygulamayı kapatıp aç.

## Trackpad ayarları

System Settings > Trackpad > More Gestures:

- Swipe between full-screen applications: **4 parmak**
- Mission Control ve App Exposé: **4 parmak** (3 parmakta kalırsa pencere küçültme ve ekran görüntüsüyle çakışır)
- Swipe between pages: 3 parmak **olmasın**

Look up için 3 parmakla dokunma ve Accessibility'deki 3 parmakla sürükleme kapalı olmalı.

## Ayarlar

- Hassasiyet, bekletme süresi, otomatik başlatma: menü çubuğundaki el simgesi
- Kenar şeritlerinin genişliği ve kademeleri: `gesture.h` içindeki `GR_EDGE_...` değerleri
- Seçim hızı: `AreaScreenshot.swift` içindeki `gain`
- Hangi hareket ne yapsın: `AppDelegate.swift` içindeki `handle`

Tanıma testleri:

    cc -I Sources/CGesture/include Sources/CGesture/gesture.c Tests/gesture_test.c -lm -o /tmp/t && /tmp/t

## Sorun olursa

Menüdeki ilk satır son algılanan hareketi gösterir.

- **Hareket görünüyor ama "izin yok" diyor:** Yeniden derleyince macOS eski izni geçersiz sayabilir.
  İzin listesinden Fiske'yi **-** ile sil, **+** ile Uygulamalar klasöründen yeniden ekle, uygulamayı kapatıp aç.
- **"Trackpad okunamadı":** Apple'ın belgelemediği MultitouchSupport değişmiş olabilir.
  Uygulama bu yüzden App Store'a da konamaz.
