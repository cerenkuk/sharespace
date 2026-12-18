# Güven ve iletişim entegrasyonu

18 Aralık 2026. Hedef integration/sharespace; başlangıç cd27298. Kaynak modül feature/trust-communication-management / 39e3756. main korunur.

## Gerçek kimlik ve veri

CommunityDevelopmentAuth, geliştirme erişim anahtarı ekranı ve config'den üretilen demo kullanıcı/ilan listeleri kaldırıldı. Tüm community controller'ları ve SignalR hub'ı ortak JWT kimliğini kullanır. Yönetim uçları ek olarak JWT Admin rolü ister. Üyelik rolü için yeni bir istemci/API yetki yükseltme yolu eklenmedi; yönetici rolü yetkili veritabanı işlemiyle atanır ve yeni giriş token'ına yansır.

CommunityDirectory her HTTP isteğinde ortak Users/UserProfiles/UserRoles ve Items tablolarından yalnız gerekli alanları asenkron projekte eden, request-scoped bir görünüm sağlar. Şifre hash'i, e-posta ve telefon kişi listesine taşınmaz. Konuşma üyeleri/gönderen, yorum yazarı/alıcı, bildirim alıcısı, şikâyet sahibi, puan sahibi, cihaz kullanıcısı ve moderatör gerçek User FK'larıyla bağlıdır. Yorum/sürdürülebilirlik gerçek Reservation'a; moderasyon gerçek Item'a bağlıdır.

## Mesajlar ve canlı iletişim

Konuşmalar gerçek iki kullanıcı arasında açılır; kullanıcı kimliği JWT'den gelir. Aynı ikili ters sırada da aynı konuşmaya döner. Başkasının konuşmasını/mesajlarını listelemek veya o konuşmaya yazmak 404 döndürür. Mesaj sayfalaması 50 kayıt ve zaman+kimlik imleci kullanır. Boş mesaj reddedilir. Aynı MessageId ve içerikle tekrar gönderim yeni mesaj/bildirim üretmez; aynı kimlikle farklı içerik çatışmadır.

/hubs/community JWT ister. Sunucu bağlantıyı yalnız doğrulanmış kullanıcının kimliğindeki gruba ekler; istemcinin keyfi gruba katılma metodu yoktur. MessageAdded yalnız gönderen/alıcı gruplarına yayımlanır. Kalıcı mesaj HTTP ile kaydedilir; SignalR veya isteğe bağlı push hatası kaydı geri almaz. Mobil canlı bağlantı kesilince HTTP geçmişi ve yeniden bağlanma yolu korunur.

## Kiralamalar, yorum ve puan

Yalnız tamamlanmış kiralamanın gerçek kiracısı/sahibi karşı tarafı değerlendirebilir. Alıcı ve yazar istemciden seçilmez. ReservationId+AuthorId benzersizdir; yıldız 1–5 kısıtı ve tekrar gönderimde 409 vardır. Üçüncü hesap ilgili kaydı değerlendiremez.

Güven hesabı modülün mevcut ağırlıklarını ve minimum üç tamamlanmış kiralama kuralını korur; gerçek rezervasyon durumları, teslim/iade kayıtları, alınan yorumlar ve onaylanmış şikâyetlerden beslenir. Veri yetersizse puan null'dır. Sonuç bir garanti veya otomatik yaptırım değildir. Sürdürülebilirlik raporu tamamlanan kiralama ve farklı eşya sayılarını verir; ölçülmemiş çevresel tasarruf iddiası üretmez ve tekrar okuma kayıtları çoğaltmaz.

## Bildirim ve yönetim

Talep oluşturma, onay/ret, iptal ve QR teslim/iade olaylarının Notification satırları aynı SaveChanges/transaction içinde kaydedilir; dış teslim yalnız commit sonrasında denenir. EventKey benzersizliği ve mevcut olay kontrolü tekrarları önler. Yaklaşan teslim/iade için periyodik hatırlatıcı gerçek kullanıcı ve ilan ilişkilerini kullanır. Bildirim listesi/okundu işlemi yalnız alıcıya açıktır; okundu zamanının tekrar yazılması önlenir. Kalıcı bildirimler Firebase kapalıyken de çalışır.

Şikâyet sahibi JWT'den alınır; kiralama şikâyeti ilgili taraflarla sınırlıdır. Admin gerçek kullanıcı/ilan istatistiklerini görür, karar açıklamasıyla şikâyeti sonuçlandırır. İlanı kaldırmak hem ListingModeration kaydı hem IsActive=false değişikliği yapar. Moderasyon aramayı/yeni rezervasyonu/onayı engeller; sahibi PUT ile yeniden yayımlayamaz. Eski kiralama ve kanıt kayıtları korunur.

## Mobil ve isteğe bağlı Firebase

Ana sayfadaki Güven ve iletişim ortak hesapla doğrudan açılır; yeniden anahtar/parola istenmez. HTTP ve WebSocket istekleri aynı API adresini ve güncel oturum token'ını alır. Sohbet, bildirim, yorum, puan, şikâyet, sürdürülebilirlik ve yalnız gerçek admin'e görünen yönetim ekranları bağlandı. Bildirim okuma/yenileme ve başarısız oturumu yeniden deneme akışlarındaki Future-returning setState hataları giderildi ve regresyon testine alındı.

Telefon push'u isteğe bağlıdır: Android app/google-services.json yerelde sağlanmalı, COMMUNITY_FIREBASE=true ile derlenmeli; backend Community__Firebase__ProjectId ve Google application-default credentials ile yapılandırılmalıdır. Google services Gradle eklentisi yalnız yerel JSON varsa uygulanır. JSON/servis hesabı ve anahtarlar bu commit'e eklenmedi. İzin ve yapılandırma yoksa in-app bildirimler kullanılabilir. Kaynak modülün push yaşam döngüsü korunur: community alanından çıkarken dinleyiciler ve bu alanda açılan cihaz kaydı kapatılır; genel uygulama ömrü boyunca kalıcı arka plan push'u ayrıca ürünleştirilmelidir.

## Doğrulama

- 52 backend testi geçti: önceki 35 + 12 güven hesabı/boundary testi + 5 HTTP/SignalR entegrasyon testi. Gerçek kayıt/giriş JWT'leri, konuşma üyeliği/idempotency, gerçek SignalR WebSocket mesajı, yorum yetkisi, gerçek kiralama puanı/raporu, bildirim gizliliği/hatırlatıcı tekrarı, cihaz kaydı sahipliği, Admin rolü ve moderasyonun ilan/rezervasyona etkisi doğrulandı.
- HTTP testleri izole SQLite kullanır; community tarih sıralamaları test modelinde UTC ticks ile eşlenir. Üretim PostgreSQL modelinde timestamp alanları korunur. Backend build 0 hata/0 uyarı.
- 55 Flutter testi geçti; flutter analyze temiz. Yeni testler ortak adres/token yenilenmesi, oturum hatası/yeniden deneme, geliştirme anahtarsız giriş, admin görünürlüğü ve bildirim okuma/yenilemeyi kapsar.
- IntegratedCommunity migration'ı ortak zincire eklendi; önceki migration'lar korunur. Modelde bekleyen fark yok; PostgreSQL idempotent SQL üretildi. Canlı PostgreSQL uygulama/geri yükleme, Firebase cihaz push teslimi ve fiziksel Android/iOS kabulü henüz yapılmadı.

Android debug derlemesi denendi. Eksik SDK Platform 34 resmî paketle tamamlandı; ardından gereken Platform 35 indirmesi zaman aşımına uğradı (resmî Google adresinden doğrudan indirme de tamamlanmadı). Bu nedenle APK derlemesi tamamlanamadı ve cihazda çalışabilirlik doğrulanmış sayılmamalıdır. Derleme başında firebase_core için ileride built-in Kotlin uyumu gerektirebileceğine dair Flutter uyarısı da görüldü; bu aşamada bağımlılık ana sürümleri/AGP değiştirilmedi.

## Main öncesi kabul

Tüm branch'lerin başları yeniden kontrol edilmeli; ortak migration zinciri boş PostgreSQL ve mevcut verinin kopyasında çalıştırılmalı. Eski demo kimlikleri/favoriler için önceki entegrasyon notlarındaki veri taşıma koşulları geçerlidir. Gerçek iki hesap/iki cihazla ilan → talep → mesaj → onay → fotoğraf/QR → iade → yorum/güven → bildirim akışı denenmeli. Git, PostgreSQL ve upload yedekleri ile geri yükleme kontrolü tamamlanmadan main'e birleştirme yapılmamalı.
