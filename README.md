# ShareSpace · mobil-proje

[Türkçe](#türkçe) | [English](#english)

## Türkçe

### Proje hakkında

ShareSpace, kişilerin eşyalarını kiralamasını destekleyen ekip mobil uygulaması projesidir. Mobil istemci Flutter/Dart, ana API ASP.NET Core/C#, veri katmanı PostgreSQL/Entity Framework Core ve görüntü karşılaştırma servisi Python/FastAPI/OpenCV ile geliştirilir. Flutter projesi Android Studio ile açılabilir.

### Bu branch’in kapsamı

`feature/reservation-qr-image-processing` branch’i rezervasyon oluşturma/listeleme/iptal, eşya sahibi için demo onay/ret işlemleri, QR gösterme ve kamerayla okutma, teslim–iade kayıtları, fotoğraflar, hasar bildirimleri ve görüntü karşılaştırma prototipini içerir.

Temel Android akışları gerçek telefonda denenmiştir. Gerçek JWT kimlik doğrulaması ve ilan sahibine göre yetkilendirme, ekip modülleriyle birleştirme aşamasında tamamlanmalıdır. Demo ekranları gerçek kullanıcı yetkilendirmesi sağlamaz. Görüntü karşılaştırması inceleme desteğidir; güvenilir otomatik hasar kararı verdiği henüz doğrulanmamıştır.

### Klasörler

| Yol | İçerik |
| --- | --- |
| `backend/src/ShareSpace.Api` | ASP.NET Core API, iş kuralları ve EF Core modelleri |
| `backend/tests/ShareSpace.Api.Tests` | Backend testleri |
| `mobile` | Flutter mobil uygulaması |
| `services/image-comparison` | Python görüntü doğrulama, hizalama ve karşılaştırma servisi |
| `docs` | Kurulum, modül kapsamı ve entegrasyon belgeleri |

### Başlangıç ve belgeler

- [PostgreSQL ve yerel servis kurulumu](docs/postgresql-setup.md)
- [Flutter uygulamasını çalıştırma](mobile/README.md)
- [Rezervasyon modülünün kapsamı](docs/reservation-module.md)
- [Ayrıntılı devir, testler ve kalan işler](docs/module-handoff.md)

Backend testlerini depo kökünden çalıştır:

```powershell
dotnet test backend/ShareSpace.sln
```

Görüntü değerlendirme aracı belirsiz sonuçları ve giriş hatalarını başarılı karşılaştırmalardan ayrı sayar. Kullanım ayrıntıları devir belgesindedir. Gerçek parolalar ve kişisel fotoğraflar Git’e eklenmemelidir.

## English

### About the project

ShareSpace is a team mobile application project for peer-to-peer item rentals. It uses Flutter/Dart for the mobile client, ASP.NET Core/C# for the main API, PostgreSQL/Entity Framework Core for persistence, and Python/FastAPI/OpenCV for image comparison. The Flutter project can be opened in Android Studio.

### Scope of this branch

The `feature/reservation-qr-image-processing` branch contains reservation creation/listing/cancellation, demo owner approval/rejection, QR display and camera scanning, delivery/return records, photos, damage reports, and the image-comparison prototype.

Core Android workflows have been exercised on a physical phone. Real JWT authentication and listing-owner authorization still require integration with the team's modules. Demo screens do not provide real user authorization. Image comparison supports human review; reliable automatic damage adjudication has not been established.

### Repository layout

| Path | Contents |
| --- | --- |
| `backend/src/ShareSpace.Api` | ASP.NET Core API, domain rules and EF Core models |
| `backend/tests/ShareSpace.Api.Tests` | Backend tests |
| `mobile` | Flutter mobile application |
| `services/image-comparison` | Python image validation, registration and comparison service |
| `docs` | Setup, module scope and integration documentation |

### Getting started and documentation

- [PostgreSQL and local service setup](docs/postgresql-setup.md)
- [Running the Flutter application](mobile/README.md)
- [Reservation module scope](docs/reservation-module.md)
- [Detailed handoff, tests and remaining work](docs/module-handoff.md)

Run backend tests from the repository root:

```powershell
dotnet test backend/ShareSpace.sln
```

The image-evaluation tool counts inconclusive outcomes and input errors separately from completed comparisons. See the handoff document for usage. Real passwords and private photos must not be committed to Git.
