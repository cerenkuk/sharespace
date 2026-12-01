# ShareSpace mobil uygulaması / ShareSpace mobile application

[Türkçe](#türkçe) | [English](#english)

## Türkçe

### Neler içeriyor?

Flutter uygulaması rezervasyon talebi, kiralama listesi, demo eşya sahibi ekranı, teslim/iade QR işlemleri, fotoğraflar, hasar notları ve görsel karşılaştırma akışlarını içerir. Arayüz ve tarih seçici Türkçedir. Gerçek kullanıcı ve ilan bağlantıları henüz ekip modüllerine bağlanmamıştır.

### Çalıştırmadan önce

1. Depo kökündeki [yerel servis kurulumunu](../docs/postgresql-setup.md) tamamla.
2. API’nin `5125`, görüntü servisinin `8001` portunda çalıştığını doğrula.
3. Android Studio’da `mobile` klasörünü aç; yalnızca `android` alt klasörünü açma.
4. Bu klasörde paketleri yükleyip cihazları listele:

```powershell
flutter pub get
flutter devices
```

### Android emülatörü

Emülatörü açıp çalıştır. Emülatörde `10.0.2.2`, bilgisayarın yerel adresine ulaşmak için kullanılır:

```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:5125
```

Birden fazla cihaz varsa Flutter’ın gösterdiği Android cihazını seç.

### USB ile fiziksel Android telefon

Telefonda geliştirici seçeneklerini ve USB hata ayıklamayı aç, bilgisayar iznini kabul et. `flutter devices` çıktısındaki cihaz kimliğini aşağıdaki değişkene yaz:

```powershell
$deviceId = 'YOUR_DEVICE_ID'
adb -s $deviceId reverse tcp:5125 tcp:5125
flutter run -d $deviceId --dart-define=API_BASE_URL=http://127.0.0.1:5125
```

`adb` PATH içinde değilse Android SDK’nın `platform-tools` klasöründeki `adb.exe` dosyasını kullan. USB bağlantısı veya hata ayıklama oturumu yeniden kurulduğunda yönlendirmeyi tekrar uygulaman gerekebilir. QR testi için kodu gösteren ikinci bir ekran gerekir. Kodlar beş dakika geçerlidir ve tek kullanımlıktır.

### Ekran akışı

- **Kiralamalarım ve fotoğraflarım:** kiracı kayıtları ve teslim/iade adımları.
- **Gelen talepler ve QR okutma:** eşya sahibi demo işlemleri.
- **Teslim ve iade:** fotoğraflar, isteğe bağlı karşılaştırma, notlar ve QR gösterme.

İade fotoğrafını iade QR’ı doğrulanmadan önce kaydet. Tamamlanmış kayıtlarda fotoğraflar/notlar görünür; QR işlemi yeniden açılmaz. Demo kimlikleri gerçek rol yetkilendirmesi değildir.

Görsel karşılaştırmada iki fotoğrafta da aynı eşya yüzünü seç. “Genel görünüm benzer” sonucu, yüzeyin hasarsız olduğunun kanıtı değildir. Belirsiz sonuçlar elle incelenmelidir; gerçek çekimlerde doğruluk geliştirmesi devam etmektedir.

### Kontroller ve platform sınırları

```powershell
flutter analyze
flutter test
```

Son kaydedilen doğrulamada 9 Flutter testi geçmiştir. Android APK gerçek OPPO Reno5 Lite üzerinde denenmiştir. iOS dosyaları mevcuttur; iOS derlemesi Windows’ta yapılmamıştır ve macOS/Xcode gerektirir. İstemcinin ağ katmanı `dart:io` kullandığı için bu sürüm web istemcisi olarak doğrulanmamıştır.

[Flutter belgeleri](https://docs.flutter.dev/) · [Ayrıntılı devir notları](../docs/module-handoff.md)

## English

### What is included?

The Flutter application includes reservation requests, rental lists, a demo owner inbox, delivery/return QR workflows, photos, damage notes and image comparison. The interface and date picker are Turkish. Real user and listing integration still depends on the team's modules.

### Before running

1. Complete the [local service setup](../docs/postgresql-setup.md) from the repository root.
2. Check that the API runs on `5125` and the image service on `8001`.
3. Open the `mobile` folder in Android Studio, rather than only its `android` subfolder.
4. Install packages and list devices from this folder:

```powershell
flutter pub get
flutter devices
```

### Android emulator

Start the emulator and run the application. The emulator uses `10.0.2.2` to reach the host computer:

```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:5125
```

If multiple devices are available, select the Android device shown by Flutter.

### Physical Android phone over USB

Enable developer options and USB debugging on the phone, then accept the computer authorization. Set the following variable to the device identifier shown by `flutter devices`:

```powershell
$deviceId = 'YOUR_DEVICE_ID'
adb -s $deviceId reverse tcp:5125 tcp:5125
flutter run -d $deviceId --dart-define=API_BASE_URL=http://127.0.0.1:5125
```

If `adb` is not on PATH, use `adb.exe` from the Android SDK's `platform-tools` directory. Reapply the port forwarding after reconnecting USB or restarting the debugging session if needed. QR testing requires a second screen displaying the code. Codes expire after five minutes and can be used once.

### Screen workflow

- **Kiralamalarım ve fotoğraflarım:** renter records and delivery/return steps.
- **Gelen talepler ve QR okutma:** demo owner actions.
- **Teslim ve iade:** photos, optional comparison, notes and QR display.

Save the return photo before the return QR is verified. Completed records retain photos/notes; their QR actions are not reopened. Demo identities do not implement real role authorization.

Select the same object face in both comparison photos. “Similar overall appearance” does not prove that the surface is damage-free. Inconclusive results require manual inspection; accuracy on independent real captures is still being improved.

### Checks and platform limits

```powershell
flutter analyze
flutter test
```

The most recently recorded verification passed 9 Flutter tests. The Android APK was exercised on a physical OPPO Reno5 Lite. iOS files are included, but an iOS build was not run on Windows and requires macOS/Xcode. The network client uses `dart:io`, so this version has not been validated as a web client.

[Flutter documentation](https://docs.flutter.dev/) · [Detailed handoff notes](../docs/module-handoff.md)
