# Test ödemeleri ve Google girişi

Bu sürümde ödeme tamamen simülasyondur. Bir ödeme sağlayıcısına bağlanmaz ve tahsilat yapmaz. Kiracı, ilan sahibinin onayladığı kiralamanın detayından **Test ödeme ve işlem geçmişi** ekranını açar. Tutarlar sunucuda, kiralama oluşturulurken sabitlenen ücret ve depozitodan hesaplanır.

## Örnek kartlar

| Senaryo | Kart numarası | Son kullanım | Test CVV |
| --- | --- | --- | --- |
| Başarılı | 4242 4242 4242 4242 | 12/30 | 123 |
| Reddedilen | 4000 0000 0000 0002 | 12/30 | 123 |

Yalnızca bu örnekler kabul edilir. Gerçek kart bilgisi girilmemelidir. Kart numarası, ad, son kullanım ve CVV API isteğinde, ödeme tablosunda veya uygulama tercihlerinde tutulmaz. Sunucu yalnızca deneme kimliği ve `success` / `decline` senaryosu alır. Tekrarlanan istek aynı deneme kimliğiyle aynı sonucu verir; aynı kiralama ikinci kez başarıyla ödenemez. İade sonrası da ikinci ödeme alınmaz.

İptal edilmiş veya tamamlanmış kiralamada kiracı test iadesi oluşturabilir. Yönetici test ödeme kayıtlarından test iadesi yapabilir. İade de simülasyondur.

## Yönetici paneli

`Admin` rolü olan kullanıcı normal giriş ekranından giriş yapar. Sol menüde **Yönetici paneli** görünür. Özel bir yönetici parolası uygulamaya gömülmez. Mevcut yönetim özellikleri korunur; grafikler ve test ödeme kayıtları eklenir. Test tutarları gerçek gelir olarak sunulmaz. Grafik tarihleri UTC'dir; ödeme oluşturulma tarihi ve iade tarihi ayrı işlenir.

## Google kurulumu

Android OAuth istemcisi, uygulamanın paket adı ve imzalama sertifikasıyla eşleşmelidir. Backend'in `Google__ClientId` ortam değişkeni aynı projenin Web OAuth istemci kimliğidir. Bu kimlik gizli anahtar değildir; uygulama `/api/auth/providers` üzerinden alır. Google istemci sırrı, Firebase yönetici anahtarı veya servis hesabı APK'ya konmaz.

Sunucu Google kimlik belirtecini resmi Google doğrulama kütüphanesiyle ve beklenen audience ile doğrular. Yalnızca doğrulanmış Google e-postaları kabul edilir. Mevcut e-posta hesabı otomatik birleştirilmez; kullanıcı önce ShareSpace şifresiyle giriş yapıp profilinden aynı e-postalı Google hesabını bağlar. Google girişi yönetici rolü vermez.

Google yapılandırılmamışsa giriş tamamlanmış gibi gösterilmez; kullanıcıya kurulumun eksik olduğu bildirilir. Gerçek cihazda Google hesap seçimi, hesap bağlantısı ve tekrar giriş ayrıca denenmelidir.

## Şifre değiştirme

Profil düzenlemeden mevcut şifre doğrulanarak yeni şifre belirlenebilir. Eski yenileme oturumları iptal edilir, mevcut cihaz için yeni oturum verilir. Şifre alanlarındaki göz simgesi yalnızca ekrandaki görünürlüğü değiştirir.

## Kontroller

- `dotnet test backend/tests/ShareSpace.Api.Tests`
- `flutter analyze` ve `flutter test` (`mobile` klasöründe)
- `python scripts/verify_postgresql_migrations.py`: geçici PostgreSQL konteynerinde migration, veri koruma, kimlik/ödeme tekilliği ve gerçek grafik sorguları. Canlı veritabanı kullanılmaz.

Dağıtımdan önce veritabanı yedeği ve entegrasyon branch'i kontrol edilir. `main` bu iş kapsamında değiştirilmez.
