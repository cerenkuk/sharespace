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

### Referanslı kamera çekimi

“Fotoğraf çek” uygulama içindeki arka kamerayı açar. İadede en son teslim fotoğrafı yarı saydam gösterilir; görünürlüğünü ve saydamlığını değiştirebilirsin. Aynı yüzü, açıyı ve uzaklığı eşleştir; çekimi inceleyip “Fotoğrafı kullan” ile yükle. Geri dönmek yükleme yapmaz. Galeriden seçim kullanılabilir.

Ekran teslim fotoğrafının yönüne döner. Netlik/pozlama destekleyen cihazlarda çekim için sabitlenir; ayrı çekimlerin ışığını eşitlemez. JPEG referansın oranına ortadan kırpılır, EXIF yönü düzeltilir ve uzun kenarı en fazla 2000 piksel olur. Referans kaydedilen fotoğrafa eklenmez. Yeni `camera` ve `image` paketleri kullanılır; kamera Android API 24 ve iOS 13 veya üstünü gerektirir.

Bu rehber yeni çekimleri eşleştirmeye yardımcı olur; eski fotoğrafları düzeltmez ve hasarsızlık garantisi vermez. Kamera izni veya referans yükleme hatasında açıklama ve yeniden deneme sunulur. Yeni kamera akışının fiziksel cihazda çekim kontrolü henüz kullanıcıyla tamamlanmalıdır.

### Fotoğrafları yan yana inceleme

Aktif veya tamamlanmış kayıtta iki fotoğraf mevcutsa “Yan yana incele” açılır. En son teslim ve en son iade fotoğrafı, tarihleriyle gösterilir. + / − düğmeleriyle veya iki parmakla 8 kata kadar büyütüp her fotoğrafı ayrı kaydırabilir, “Alt alta göster” ile düzeni değiştirebilir ve “Görünümü sıfırla” ile başlangıca dönebilirsin. Görseller kırpılmadan görüntü alanına sığdırılır. Otomatik karşılaştırmanın belirsiz sonuç ekranındaki “Fotoğrafları incele” de aynı ekrana gider. Fotoğraf yüklenemezse yeniden deneme sunulur. Çift dokunma 2,5 kata büyütür; tekrar çift dokunma başlangıç görünümüne döner. Bu ekran inceleme içindir; otomatik hizalama veya hasar kararı uygulamaz, fotoğrafları değiştirmez.

### Otomatik sonuçtaki renkler

Kırmızı kutular değişiklik adayıdır. Turuncu kutular yeterli çevre bilgisi bulunmayan kenar bölgeleridir; fotoğrafları büyüterek elle kontrol et. Turuncu kutu hasar bulunduğu anlamına gelmez. Kırmızı kutu olmaması da tüm eşyanın hasarsız olduğunu kanıtlamaz. Küçük karşılaştırma alanında daha geniş alan seçme yönlendirmesi gösterilir.

### QR doğrulama ve bağlantı durumu

Kiracı kodu gösterirken uygulama etkin olduğu sürece doğrulamayı üç saniyede bir kontrol eder. Eşya sahibi okuttuğunda QR ekranı kapanır ve kiralama ekranı doğrulamayı bildirir. “Teslim/İade durumunu kontrol et” ile elle de kontrol edebilirsin. Kod oluşturulamadıysa bağlantı, geciken yanıt veya okunamayan sunucu bilgisi ayrı açıklanır. “QR kodunu oluştur” ile yeniden deneyebilirsin; uygulama POST işlemini otomatik tekrarlamaz. Ayrıntılı [QR kontrol kaydı](../docs/qr-manual-audit.md).

Eşya sahibi ekranında teslim/iade doğrulaması kalıcı bilgi alanında görünür. Sonuç alınamazsa önce sunucudaki kayıt kontrol edilir; bilinmeyen sonuç başarısız sayılmaz. İki rolde de elle durum kontrolü vardır. Belirsiz tarama sonucu kısa süre GET ile tekrar kontrol edilir; bu sırada yeniden okutma kapalıdır. Başarılı teslimden sonra yanlış “bağlantı kurulamadı” uyarısı üreten liste yenileme hatası ve aynı hatanın kiralama listesindeki karşılığı düzeltildi.

### Kontroller ve platform sınırları

```powershell
flutter analyze
flutter test
```

Son kaydedilen doğrulamada 38 Flutter testi geçmiştir. Android APK gerçek OPPO Reno5 Lite üzerinde denenmiştir. iOS dosyaları mevcuttur; iOS derlemesi Windows’ta yapılmamıştır ve macOS/Xcode gerektirir. İstemcinin ağ katmanı `dart:io` kullandığı için bu sürüm web istemcisi olarak doğrulanmamıştır.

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

### Guided camera capture

“Fotoğraf çek” opens the in-app rear camera. Returns show the latest delivery photo as a translucent reference with visibility and opacity controls. Match the same face, angle and distance; review the shot and upload with “Fotoğrafı kullan”. Going back uploads nothing. Gallery selection remains available.

The screen follows the reference orientation. Focus/exposure are locked where supported, without equalizing lighting across sessions. The JPEG is center-cropped to the reference ratio, EXIF orientation is baked in, and the longest edge is limited to 2000 pixels. The reference is never blended into the saved photo. New dependencies are `camera` and `image`; camera requires Android API 24 or iOS 13 and later.

This guidance helps match new captures; it does not repair old photos or guarantee an undamaged object. Permission/reference failures provide explanation and retry. The new capture workflow still needs a physical-device shot checked with the user.

### Side-by-side photo review

“Yan yana incele” opens when an active/completed rental has both photos. The latest delivery and return photos appear with their timestamps. Use + / − buttons or pinch to zoom up to 8×, pan each photo independently, switch to a stacked layout, or reset both views. Photos fit the viewport without cropping. “Fotoğrafları incele” on an inconclusive automatic result opens the same screen. Failed images offer retry. Double-tap zooms to 2.5×; a second double-tap resets that photo. This is a review view: it applies no automatic alignment/damage decision and does not modify stored photos.

### Automatic-result colors

Red boxes are change candidates. Orange boxes are border regions without sufficient observed neighborhood; zoom in and inspect them manually. Orange does not mean damage was found. No red boxes does not establish that the entire item is undamaged. Insufficient comparison area prompts a wider selection.

### QR confirmation and connectivity

While the renter displays a code and the app is active, confirmation is checked every three seconds. Owner verification closes the QR screen and updates the rental view. A manual status-check button is also available. Failed issuance distinguishes connectivity, timeout and unreadable server responses. Retry using “QR kodunu oluştur”; POST operations are not retried automatically. See the [QR audit](../docs/qr-manual-audit.md).

Owner confirmation appears in a persistent information panel. Unknown outcomes are reconciled with server records rather than labeled failures. Both roles offer manual status checks. Unknown scan outcomes get a bounded period of GET checks while rescanning is disabled. The list-refresh bug that incorrectly showed a connection failure after successful delivery, and the equivalent renter-list bug, were fixed.

### Checks and platform limits

```powershell
flutter analyze
flutter test
```

The most recently recorded verification passed 38 Flutter tests. The Android APK was exercised on a physical OPPO Reno5 Lite. iOS files are included, but an iOS build was not run on Windows and requires macOS/Xcode. The network client uses `dart:io`, so this version has not been validated as a web client.

[Flutter documentation](https://docs.flutter.dev/) · [Detailed handoff notes](../docs/module-handoff.md)
