# İlan ve arama entegrasyonu

18 Aralık 2026. Hedef: integration/sharespace. Kullanıcı/profil temeli: 91a47f6. İlan kaynağı: feature/items-search-ai / 431a8e2. Güncel rezervasyon/QR/görüntü dosyaları korunarak modül taşındı; eski demo rezervasyon ekranları üzerine yazılmadı.

## Davranış

- İlan oluştururken OwnerId yalnız doğrulanmış JWT'den alınır. İstemcinin ownerId göndermesine ihtiyaç yoktur; gönderilse bile DTO tarafından kullanılmaz. Items.OwnerId, Users.Id'ye Restrict FK ile bağlıdır.
- PUT/DELETE/fotoğraf yükleme yalnız sahibine açıktır. Oturumsuz çağrı 401, başka hesaba ait veya bulunmayan ilan 404 döndürür.
- GET /api/items/mine, yalnız oturumdaki hesabın aktif/pasif ilanlarını verir. Genel arama yalnız aktif ilanları döndürür; pasif detay ve fotoğraf yalnız sahibine açıktır. DELETE kaydı silmek yerine yayından kaldırır. Düzenleyerek tekrar yayınlanabilir.
- Kategori, kelime, şehir/ilçe, ücret, konum/yarıçap ve tarih filtreleri; fiyat/mesafe sıralaması korunur. Tarih uçları dahildir; Pending/Approved/Active rezervasyonlar ve kapatılmış tarih aralıkları sonuçtan çıkarılır. Eksik/ters tarih ve geçersiz fiyat/konum aralığı 400 döndürür. Müsait arama sonucu eşzamanlı rezervasyon garantisi değildir; son rezervasyon çakışma kontrolü ayrı korunmuştur.
- Oluşturma ve güncelleme aynı başlık, ücret, depozito, yaş, kategori ve konum doğrulamasını kullanır.
- Favori ItemId artık gerçek ilana FK ile bağlıdır; olmayan/pasif ilan favoriye eklenemez. Kiralama geçmişi ilan başlığını getirir. Bu aşamada demo rezervasyonlara User/Item FK zorlanmaz; gerçek rezervasyon yetkisi bir sonraki aşamadır.
- Altı kategori migration ile sabit kimliklerden oluşturulur. Kategori slug'ları Python niyet çıkarımı ve C# fallback ile aynı sözleşmeyi kullanır. Demo kullanıcı/ilan eklenmez; EnsureCreated veya SQLite'a otomatik geçiş eklenmedi.
- Fiyat önerisi oturum gerektirir. İsteğe bağlı ItemId yalnız sahibinin ilanını referans alabilir. AI arama servisi ulaşılamazsa kural tabanlı fallback kullanılır; sıfır eşleşmeli ilanlar önerilmez. Bu, kural tabanlı aramadır; LLM servisi değildir.

## Mobil akış

Ana sayfa → Kategorileri keşfet: gerçek kategori ve arama API'si. İlan ekle: oturumdaki kullanıcı adına kayıt ve fotoğraf yükleme. Kullanıcı ilanlarım: sunucunun hesap bazında döndürdüğü liste, düzenleme ve yayından kaldırma. İhtiyaca göre ara: AI arama ekranı. API_BASE_URL kullanıcı modülüyle ortaktır; sabit demo OwnerId kaldırıldı. Pasif ilan fotoğraflarında sahibin oturum başlığı kullanılır.

İlan detayındaki rezervasyon düğmesi bu aşamada kapalıdır. Bağımsız rezervasyon demosu korunur. İlanı demo kiracı kimliğiyle kiralanmış gibi göstermemek için gerçek JWT rezervasyon bağlantısı sonraki aşamada tamamlanacaktır.

## Migration ve kurulum

AddUserOwnedItems, mevcut AddAuthProfile sonrasına eklenir: Categories, Items, ItemImages, ItemAvailability, PriceSuggestions tabloları; kullanıcı/kategori/ilan FK'ları; Favorite→Item FK'sı ve kategori verileri. Eski migration dosyaları değiştirilmedi. Geri alma Down işlemi yeni ilan tablolarını kaldırır; veri bulunan ortamda yedeksiz uygulanmamalıdır.

Gerçek veritabanına migration uygulanmadı. Daha önce bağımsız auth sürümünde rastgele ItemId ile favoriler oluşturulduysa yeni FK bunlarla uyumlu değildir. Migration öncesi Favorites kayıtları kontrol edilmeli; gerçek ilan kimlikleriyle eşleme planlanmalıdır. Migration bunları otomatik silmez. Bağımsız items branch'inin EnsureCreated veritabanı da bu migration geçmişine doğrudan bağlanmamalı; ayrıca veri taşıma gerekir.

PostgreSQL bağlantısı ConnectionStrings__ShareSpace, JWT anahtarı Jwt__Key ile sağlanır. docker compose içindeki ai-assistant localhost:8002 üzerinde, görüntü servisi localhost:8001 üzerinde çalışır. Backend AiAssistant__BaseUrl ile farklı AI adresi kullanabilir. Başlangıç mevcut MigrateAsync yolunu korur.

## Doğrulama

- 33 backend testi geçti (önceki 20 + 13 ilan/arama testi). HTTP testleri izole SQLite kullanır: sahte sahip kimliği, kullanıcı izolasyonu, yetkisiz yazma/yükleme, yayından kaldırma/yeniden yayın, filtre/sıralama, dahil tarih çakışması, konum, giriş doğrulaması, favoriler, kapak yükleme, fiyat önerisi, başlıklı geçmiş ve AI fallback.
- 45 Flutter testi geçti (önceki 40 + 5). Yeni testler bearer token, demo sahip kimliğinin gönderilmemesi, mine/update/delete, ondalık fiyat/tarih filtreleri, pasif ilanın hesap listesinde korunması ve ekran üzerinden aramayı kapsar. Flutter analyze temiz.
- AI servisinin sabitlenmiş requirements.txt ve requirements-test.txt bağımlılıklarıyla izole Python ortamında 3 unittest testi geçti. Altı kategori slug'ı, sağlık ucu, şehir/bütçe/süre, bilinmeyen sorgu ve geçersiz istek denetlendi. Komut: python -m unittest -v test_intent (servis klasöründe).
- EF has-pending-model-changes temiz. PostgreSQL için idempotent migration SQL'i üretildi ve incelendi. Canlı PostgreSQL migration/geri yükleme ve fiziksel Android/iOS denemesi yapılmadı.

Backend: dotnet test backend/ShareSpace.sln. Mobil: flutter analyze --no-pub ve flutter test --no-pub. main'e merge/push yapılmadı; yalnız integration/sharespace güncellendi.
