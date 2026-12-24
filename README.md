<p align="center"><img src="mobile/assets/branding/sharespace-logo.jpg" alt="ShareSpace logosu" width="128"></p>

# ShareSpace

**Daha az satın al, daha çok paylaş.** ShareSpace, günlük hayatta seyrek kullanılan eşyaları yakınındaki kişilerden belirli günler için kiralayabildiğin bir mobil uygulama. İlanı bulmaktan eşyanın teslimine ve iadesine kadar tüm süreç aynı uygulamada izlenir.

[Android APK v0.2.9](https://github.com/cerenkuk/sharespace/releases/download/sharespace-cloud-test-v0.2.9/ShareSpace-Bulut-Test-v0.2.9.apk) · [Sürüm notları ve SHA-256](https://github.com/cerenkuk/sharespace/releases/tag/sharespace-cloud-test-v0.2.9)

APK, mevcut Render API’sine bağlı bir Android test dağıtımıdır. Önceki ShareSpace Test kurulumuyla aynı paket kimliğini ve imzayı kullanır. Bu deponun `main` dalı kaynak projenin `main` geçmişini içerir. En son APK’nın derlendiği kaynak, [v0.2.9 etiketinde](https://github.com/cerenkuk/sharespace/tree/sharespace-cloud-test-v0.2.9) bulunur.

## Uygulamada neler var?

| Özellik | Uygulamadaki karşılığı |
| --- | --- |
| Hesap ve profil | E-posta veya Google ile giriş, oturum yenileme, profil fotoğrafı ve parola yönetimi |
| İlanlar ve keşif | İlan oluşturma ve yönetme, görseller, favoriler, kategori, şehir, fiyat ve tarih filtreleri |
| Harita ve akıllı arama | Yaklaşık konumla yakın ilanlar, liste ve harita görünümü, ihtiyaç metninden ilan önerileri ve fiyat önerisi |
| Rezervasyon ve QR | Tarih uygunluğu, ilan sahibinin onayı, kiracının fotoğraf yüklemesi ve teslim ile iadenin QR üzerinden doğrulanması |
| Görüntü karşılaştırma | Teslim ve iade fotoğraflarını hizalayıp yüzeydeki olası değişimleri incelemeye sunma |
| İletişim ve güven | İlan sahibiyle sohbet, okunmamış rozetleri, ilgili ekrana giden bildirimler, değerlendirmeler ve güven puanı |
| Yönetim ve ödeme | İlan moderasyonu, şikâyetler, şehir ve kategori grafikleri ve gerçek tahsilat yapmayan test ödeme akışı |

## Mimari ve veri akışı

```mermaid
flowchart LR
    M["Flutter ve Dart<br/>Mobil uygulama"] <-->|"HTTPS / JSON ve fotoğraf"| API["ASP.NET Core API<br/>Render"]
    API <-->|"EF Core / Npgsql"| DB[("Supabase PostgreSQL<br/>Kullanıcı, ilan, rezervasyon, sohbet")]
    API <-->|"Fotoğraf yükle / oku"| S["Supabase Storage"]
    API <-->|"Teslim ve iade görselleri"| CV["Python / FastAPI / OpenCV<br/>Görüntü karşılaştırma"]
    API <-->|"İhtiyaç metni ve arama ölçütleri"| AI["Python / FastAPI<br/>İlan asistanı"]
    API -->|"Canlı sohbet olayları"| M
    G["Google kimliği"] -->|"ID token"| M
    API -->|"Cihaz bildirimi entegrasyonu"| F["Firebase Cloud Messaging"]
    F --> M
    M -->|"Harita döşemeleri"| O["OpenStreetMap"]
```

Render, API’yi ve görüntü karşılaştırma hizmetini çalıştırır. PostgreSQL ilişkisel kayıtları, Storage ise fotoğrafların dosyalarını tutar. Canlı sohbet için SignalR kullanılır. Cihaza push teslimi Firebase yapılandırmasına bağlıdır.

### Rezervasyon, teslim ve iade

```mermaid
flowchart LR
    A["Kiracı tarih seçer"] --> B["API ilanı, fiyatı ve<br/>tarih çakışmasını kontrol eder"]
    B --> C["Talep bekliyor"]
    C --> D{"İlan sahibi karar verir"}
    D -->|"Reddeder"| E["Talep reddedildi"]
    D -->|"Onaylar"| F["Onaylandı"]
    F --> G["Kiracı teslim fotoğrafını yükler<br/>ve QR gösterir"]
    G --> H["İlan sahibi okutur<br/>Kiralama aktif"]
    H --> I["Kiracı iade fotoğrafını yükler<br/>ve iade QR’ını gösterir"]
    I --> J["İlan sahibi okutur<br/>Kiralama tamamlandı"]
```

Rezervasyon tarihleri iki uç dâhil karşılaştırılır. PostgreSQL’deki tarih aralığı kısıtı eşzamanlı isteklerde de çakışmayı engeller. Teslim ve iade QR doğrulamaları ilgili aşama kaydını ve kiralamanın durumunu tek veritabanı işlemi içinde günceller.

### Teslim ve iade fotoğrafları nasıl karşılaştırılır?

```mermaid
flowchart LR
    A["Teslim ve iade fotoğrafları"] --> B["Dosyayı doğrula<br/>İsteğe bağlı eşya alanını kırp"]
    B --> C["ORB veya SIFT ile hizala<br/>Uygun alanlarda ECC yedeği"]
    C --> D{"Ortak alan ve<br/>hizalama yeterli mi?"}
    D -->|"Hayır"| E["Belirsiz sonuç<br/>Elle incele"]
    D -->|"Evet"| F["Işık etkisini azalt"]
    F --> G["SSIM ile fark adaylarını çıkar<br/>Gabor ile doku tutarlılığını değerlendir"]
    G --> H["Fark adaylarını işaretle<br/>İnceleme için telefona döndür"]
```

Flutter, fotoğrafları .NET API’ye gönderir. API dosyaları Supabase Storage’a kaydeder ve karşılaştırma sırasında Python servisine iletir. Algoritma, yumuşak aydınlatma değişimlerinin etkisini azaltır ve kalan fark adaylarını kutularla gösterir. Son karar kullanıcı incelemesine bırakılır.

### Yakındaki ilanları bulma

```mermaid
flowchart LR
    A["İzinli cihaz konumu<br/>veya seçilen bölge"] --> B["Yaklaşık hücre merkezi"]
    B --> C["API şehir, fiyat ve tarih<br/>filtrelerini uygular"]
    C --> D["Haversine ile yaklaşık mesafe<br/>hesapla ve yarıçapı uygula"]
    D --> E["Aynı sonuçları liste<br/>ve haritada göster"]
```

Yakınlık hesabı API’de yapılır. Haritada ilanın yaklaşık bölgesi gösterilir. AI asistanı da kullanıcının cümlesinden kategori, bütçe ve süre gibi ölçütler çıkararak aynı ilan arama akışını kullanır.

## Depo yapısı

| Klasör | İçerik |
| --- | --- |
| [`mobile/`](mobile/) | Flutter ekranları, API istemcileri ve mobil testler |
| [`backend/`](backend/) | ASP.NET Core API, EF Core modelleri, migration’lar ve entegrasyon testleri |
| [`services/image-comparison/`](services/image-comparison/) | Fotoğraf doğrulama, hizalama ve yüzey farkı algoritması |
| [`services/ai-assistant/`](services/ai-assistant/) | İhtiyaç metninden arama ölçütü çıkaran FastAPI servisi |
| [`docs/`](docs/) | Modül açıklamaları, kurulum ve geliştirme notları |

## Yerelde çalıştırma

Flutter SDK, Android SDK, .NET 9 SDK ve Docker gerekir. Depo kökünden PostgreSQL ve Python servislerini başlatıp API’yi çalıştırabilirsin. Aşağıdaki yer tutucuları kendi yerel değerlerinle değiştir.

```powershell
$env:SHARESPACE_DB_PASSWORD = '<yerel-postgres-parolasi>'
docker compose up -d --build
$env:ConnectionStrings__ShareSpace = "Host=localhost;Port=55432;Database=sharespace;Username=sharespace;Password=$env:SHARESPACE_DB_PASSWORD"
$env:Jwt__Key = '<en-az-32-baytlik-rastgele-yerel-anahtar>'
dotnet run --project backend/src/ShareSpace.Api --launch-profile http
```

Android emülatörü için ayrı bir terminal aç.

```powershell
cd mobile
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:5125
```

PostgreSQL bağlantısını değiştirmek, gerçek cihazda çalıştırmak ve modülleri sınamak için [PostgreSQL kurulumu](docs/postgresql-setup.md), [mobil kurulum](mobile/README.md) ve [görüntü karşılaştırma servisi](services/image-comparison/README.md) belgelerine bakabilirsin.

## Proje ekibi

| Geliştirici | Sorumluluk |
| --- | --- |
| Elif Cemre Yazıcı | Kimlik doğrulama ve profil |
| Dilan Buğaçayır | İlanlar, arama ve AI asistanı |
| Esma Nur Yılmaz | İletişim, güven ve yönetim |
| Emine Ceren Kuk | Rezervasyon, QR, görüntü işleme, harita ve yakındaki ilanlar |
