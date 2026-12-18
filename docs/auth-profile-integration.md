# Auth/profile entegrasyonu — 18 Aralık 2026

integration/sharespace, rezervasyon 1efed5d üzerinden hazırlanmıştır. Kullanıcı kaynağı main/auth-profile 63812cb'dir. Main değiştirilmemiştir.

Ortak API'ye JWT/BCrypt, kayıt/giriş/şifre yenileme, profil/fotoğraf ve favori uçları taşındı. Tek Persistence.ShareSpaceDbContext kullanılır. AddAuthProfile migration'ı kullanıcı tablolarını ekler; EnsureCreated ve elle şema SQL'i uygulama açılışında kullanılmaz. Kullanıcı geçmişi artık oturumdaki kiracının rezervasyonlarını sorgular; ilan başlığı ilan entegrasyonunu bekler.

Çalıştırmadan önce ortamda en az 32 bayt rastgele Jwt__Key verin. Jwt__Issuer ve Jwt__Audience appsettings içinde tanımlıdır. ConnectionStrings__ShareSpace mevcut PostgreSQL bağlantısıdır. Örnek/parola/token Git'e yazılmamalıdır. Mobil API_BASE_URL sunucu köküdür (örn. http://10.0.2.2:5125); /api istemci tarafından eklenir.

Mobil açılış, giriş/kayıt ve profil/çıkış ekranları bağlandı. Rezervasyon akışı açıkça demo olarak ayrı erişilir; gerçek sahip/kiracı JWT entegrasyonu sonraki aşamadır. İlan/kategori ekranlarının gerçek API bağlantısı sonraki modülü bekler. Şifre e-postası için SMTP ayarları gerekir.

Kaynak rezervasyon branch'inin guided_capture_page.dart dosyasında gerçek bir “tokens truncated” metni ve eksik yöntemler bulundu. Kamera başlatma/çekim, referans örtüsü, inceleme ve kontroller yeniden tamamlandı. Mevcut kamera izin ve referans hata testleri geçiyor; fiziksel cihazda kamera davranışı ayrıca doğrulanmalıdır.

Doğrulama: 20 backend testi (18 mevcut + 2 yeni HTTP akış testi), 40 Flutter testi (38 mevcut + 2 kullanıcı/profil testi). Backend HTTP testleri izole SQLite kullanır. PostgreSQL/Docker sunucusu çalışmadığından PostgreSQL üzerinde migration uygulama ve fiziksel Android testi yapılmadı. Gerçek veritabanına dokunulmadı.

AddAuthProfile migration yalnız ekleme içermelidir. Eski main veritabanından kullanıcı aktarımı bu aşamada yapılmadı; mevcut kullanıcılar varsa ayrıca veri taşıma gerekir. Favori Item FK'sı ve gerçek ilan başlıkları ilan modülünde tamamlanacaktır.
