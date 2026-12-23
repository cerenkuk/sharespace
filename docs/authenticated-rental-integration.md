# Gerçek kullanıcılarla rezervasyon, QR ve fotoğraf entegrasyonu

18 Aralık 2026. Başlangıç: integration/sharespace / 93117c4. main değiştirilmedi. Bu aşama kullanıcı/ilan entegrasyonunu kiralama yaşam döngüsüne bağlar.

## Yetki ve yaşam döngüsü

- POST /api/reservations kiracıyı yalnız JWT'den alır. İstek renterId ile başka hesap seçemez. İlan aktif ve gerçek olmalı; kişi kendi ilanını kiralayamaz. Geçmiş/ters tarihler ve ilan sahibinin kapattığı günler reddedilir. Mevcut rezervasyon çakışma denetimi ve PostgreSQL overlap kısıtı korunur.
- GET /api/reservations yalnız oturumdaki kiracının taleplerini verir. GET /api/reservations/{id} yalnız kiracı veya gerçek ilan sahibine açıktır. Client renterId query'si veri kapsamını değiştirmez. İlanı bulunmayan eski demo kayıtlar bu akışta listelenmez; silinmez.
- POST /api/reservations/{id}/actions/Cancel yalnız ilgili kiracıya açıktır. Genel durum değiştirme ucu onay/ret kabul etmez. GET /api/owner/reservations yalnız gerçek sahibin ilanlarına gelen talepleri verir; /{id}/Approve ve /Reject yalnız o sahibe açıktır. Onay sırasında aktiflik ve kapalı tarihler yeniden kontrol edilir.
- Kiracı, Approved durumunda teslim fotoğrafını; Active durumunda iade fotoğrafını yükler. POST /api/rentals/{id}/tokens/{Delivery|Return} yalnız o kiracıya açıktır ve aşamanın fotoğrafı gereklidir.
- Kiracı QR'ı gösterir; POST /api/rentals/verify yalnız gerçek ilan sahibinin kodu tüketmesine izin verir. Token artık kiracıya değil doğrulayacak sahibe bağlanır. Başka rezervasyon, amaç, taraf, geçersiz/süresi dolmuş/tekrar kullanılan kod reddedilir. Teslim Active, iade Completed durumuna geçer. QR tüketimi ve yaşam döngüsü kayıtları aynı transaction içindedir.
- /api/evidence/{reservationId} altındaki liste/fotoğraf okuma/karşılaştırma/notlar yalnız kiracı ve sahibe açıktır. Fotoğraf yükleme ayrıca yalnız kiracıya açıktır. Hasar notlarında yazan kişi, fotoğraflarda yükleyen kişi JWT'den kaydedilir. Görüntü karşılaştırma insan incelemesi içindir; otomatik ödeme/depozito kesintisi yapmaz.
- Eski /api/demo/* HTTP adapter'ları ve bağımsız demo uygulama başlangıcı kaldırıldı. Development ortamında da yetkisiz alternatif yol bırakılmadı.

## Değişmeyen ücret ve eski veri

Yeni rezervasyonda AgreedDailyPrice, AgreedDepositAmount ve iki uç dahil gün sayısından TotalPrice kaydedilir. İlan ücreti sonradan değişse de bunlar değişmez. TotalPrice kiralama bedelidir; depozito ayrıca tutulur, ödeme tahsilatı değildir.

SecureRentalSnapshots migration'ı bu üç nullable alanı ve fotoğraf/hasar kayıtlarında UploadedById/ReportedById nullable alanlarını ekler. Eski rezervasyon/evidence kayıtları silinmez veya güncel fiyatlarla geriye dönük doldurulmaz. Önceki demo QR'ları gerçek sahibin doğrulamasına uygun değildir; gerçek eşleşen kiralamada yeni kod üretilmelidir. Eski kullanıcı/ilan/dummy kimliklerinin geriye dönük eşlenmesi ayrıca planlanmalıdır. Bu nedenle tarihsel demo kayıtlara zorunlu User/Item FK eklenmedi; yeni HTTP işlemleri gerçek User JWT ve Item ilişkisini doğrular.

## Mobil

İlan detayındaki Kirala yalnız sunucunun canReserve yanıtı uygunsa açılır ve seçili gerçek ilanı tarih formuna taşır. Form artık renterId göndermez. Ana sayfa Kiralamalarım ve Gelen talepler ekranlarına bağlanır. QR listesi yenileme/uzlaştırma regresyonları korunur. Kartlarda gerçek ilan başlığı; rezervasyon detayında saklanan kiralama bedeli ve depozito gösterilir. Tarih seçicisi Türkçe yerelleştirme kullanır.

Tüm rezervasyon/fotoğraf HTTP istekleri ortak oturumdaki bearer token'ı kullanır. Özel fotoğraf önizleme, büyütme, yan yana inceleme, alan seçimi ve referanslı kamera indirmesine de başlık taşınır. İlan sahibi fotoğraf ekranını inceleyebilir; kiracıya ait kod gösterme/yükleme eylemleri sahibi için açılmaz. Sahip kodu Gelen talepler ekranında okutur.

## Testler ve sınırlar

- 35 backend testi geçti. Yeni iki HTTP akış testi üç gerçek JWT hesabıyla kayıt, ilan, kiralama, sahip kararı, özel fotoğraf erişimi, QR, teslim/iade, yanlış taraf/tekrar kullanım, iptal, müsaitlik ve ücretlerin sabit kalmasını kapsar. Eski QR/alan seçimi servis testleri gerçek sahip kimliğine uyarlandı; mevcut ilan/auth testleri korundu.
- HTTP testlerinde izole SQLite ve görüntü servisi için kontrollü HTTP yanıtları kullanılır. Gerçek FastAPI ile ağ zinciri bu turda yeniden çalıştırılmadı; Python görüntü algoritması değiştirilmedi.
- 49 Flutter testi geçti (önceki 45 + 4). Yeni testler hesap bazlı liste, bearer'lı kanıt yükleme, sahibin kiracı QR'ını gösterememesi ve gerçek ilandan tarih formuna geçişi kapsar. HTTP testleriyle widget testleri ayrı dosyalarda tutulur; widget bağlamının HTTP mock'u yerel sunucu testlerini etkilemez.
- Flutter analyze temiz; EF has-pending-model-changes temiz. PostgreSQL için idempotent migration SQL'i üretildi. Canlı PostgreSQL migration uygulaması, fiziksel iki cihazla QR/kamera denemesi ve iOS derlemesi yapılmadı. Gerçek veritabanına dokunulmadı.

## Sonraki aşama

Güven/iletişim modülünü bu gerçek User–Item–Reservation ilişkilerine bağlamak; ardından izole PostgreSQL üzerinde tüm migration zincirini ve gerçek iki cihaz akışını doğrulamak. main'e son birleştirmeden önce Git, PostgreSQL ve yükleme dosyası yedeği birlikte alınmalı.
