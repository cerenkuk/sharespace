# ShareSpace

ShareSpace; Flutter mobil istemcisi, ASP.NET Core API, PostgreSQL/EF Core veri katmanı ve Python/FastAPI yardımcı servislerinden oluşan eşya kiralama projesidir.

## Entegrasyon branch'i

`integration/sharespace` üzerinde kullanıcı girişi/profil, kullanıcıya bağlı ilanlar/arama ve gerçek taraf yetkileriyle rezervasyon–teslim–iade ve güven/iletişim akışları birleştirilmiştir. `main` son kabul aşamasına kadar korunur.

- [Kullanıcı ve profil entegrasyonu](docs/auth-profile-integration.md)
- [İlan ve arama entegrasyonu](docs/items-search-integration.md)
- [Güncel rezervasyon, QR ve fotoğraf entegrasyonu](docs/authenticated-rental-integration.md)
- [Güven ve iletişim entegrasyonu](docs/community-integration.md)
- [SDK 35, APK ve PostgreSQL kabul sonucu](docs/sdk35-postgresql-validation.md)
- [PostgreSQL kurulumu](docs/postgresql-setup.md)
- [Mobil kurulum](mobile/README.md)

`docs/module-handoff.md` ve eski modül belgelerindeki demo uçları, branch adları ve önceki test sayıları tarihsel kayıttır. Güncel yetkiler ve HTTP yolları için entegrasyon belgeleri esas alınmalıdır.

## Çalıştırma ve doğrulama

Ortamda `ConnectionStrings__ShareSpace` PostgreSQL bağlantısını ve en az 32 baytlık rastgele `Jwt__Key` anahtarını sağlayın. `docker compose up -d --build`, PostgreSQL ile görüntü/arama yardımcı servislerini başlatır; `SHARESPACE_DB_PASSWORD` gerekir. Gerçek anahtar, parola ve kişisel fotoğraflar Git'e eklenmemelidir.

```powershell
dotnet run --project backend/src/ShareSpace.Api
# Ayrı terminalde, mobile klasöründe:
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:5125
```

```powershell
dotnet test backend/ShareSpace.sln
# mobile klasöründe:
flutter analyze --no-pub
flutter test --no-pub
```

Gerçek cihaz adresi için bilgisayarın erişilebilir adresi kullanılmalıdır. Backend'in etkin dinleme portunu ve launch settings'i kontrol edin. Mevcut verili bir ortamda migration öncesi yedek ve eski demo kimliği/favori kayıtlarının uyumu doğrulanmalıdır. İzole PostgreSQL 17 migration/geri yükleme ve gerçek API kontrolleri ile Android debug derlemesi tamamlandı. Fiziksel cihaz kabulü henüz yapılmadı. Güven/iletişim modülü gerçek kullanıcı ve kiralamalarla bağlanmıştır; Firebase cihaz push teslimi ayrıca yapılandırılıp doğrulanmalıdır.

## English

This integration branch combines JWT accounts/profiles, user-owned listings/search, authenticated renter/owner reservation, photo evidence and QR delivery/return workflows, and trust, reviews, messaging, notifications and moderation. See the integration notes above for current routes, tests and remaining acceptance checks. Historical handoff documents describe earlier demo behavior. No integration changes have been merged into `main`.
