# SDK 35, Android APK ve PostgreSQL kabul kontrolü

18 Aralık 2026. Uygulama kaynağı: integration/sharespace / c753e9b. main ve mevcut uygulama veritabanı değiştirilmedi.

## Android

SDK Platform 35'in büyük dosya indirmesi zaman aşımına uğruyordu. Google'ın resmî platform-35_r02.zip paketi HTTP aralıklarına bölünerek tamamlandı; her aralığın Content-Range/uzunluğu ve birleştirilmiş 64.273.788 baytlık ZIP'in CRC kontrolü doğrulandı. SDK 35 kuruldu.

`flutter build apk --debug --no-pub` başarılı oldu. Debug APK: 176.837.650 bayt. Android build-tools apksigner ile APK Signature Scheme v2 imzası doğrulandı. SHA-256:

```
151CD3A5258101B6C5F09B62B72C1BF36B8F4575F1D739DBE30E127809B4F14C
```

APK'nın API kökü varsayılan Android emülatör adresi `http://10.0.2.2:5125`'tir. Backend ayrıca çalıştırılmalıdır. Fiziksel telefonda farklı bir backend adresi kullanılacaksa uygun `--dart-define=API_BASE_URL=...` ile derleyin. Firebase cihaz push ayarları bu derlemeye eklenmedi. Fiziksel cihaz ve iOS kabulü bu turda yapılmadı.

Derlemede firebase_core için ileri sürümlerde built-in Kotlin uyumu gerekebileceğine dair Flutter uyarısı görüldü; mevcut derleme başarıyla tamamlandı. AGP/Kotlin veya Firebase ana sürümleri değiştirilmedi.

## İzole PostgreSQL

PostgreSQL **17.11** kullanıldı. Mevcut `mobil-proje-postgres-1` yerine yalnız bu testlerin oluşturduğu geçici konteyner/veritabanları kullanıldı; test sunucuları temizlendi.

11 migration kontrolü geçti:

1. Boş PostgreSQL'e sekiz migration'ın tamamı.
2. Altı sabit kategori verisi.
3. Eski rezervasyon ve fotoğraf metaverilerinin auth/ilan yükseltmesinde korunması.
4. Community yükseltmesinde kullanıcı, ilan, favori, rezervasyon ve sabit fiyatların korunması.
5. Migration'ı tekrar uygulamanın aynı veriyi koruması.
6. Tarih uçları dahil PostgreSQL exclusion constraint ile çakışmanın reddi.
7. Community kullanıcı FK'ları ve bildirim EventKey benzersizliği.
8. pg_dump/pg_restore ile çekirdek ve community verilerinin geri gelmesi.
9. Community Down migration'ının önceki modüllerin verilerini koruması (yalnız ayrı test veritabanında).
10. Down sonrasında community Up migration'ının yeniden uygulanması.
11. Eşleşmeyen eski favorinin yükseltmeyi durdurması ve mevcut favorinin silinmemesi. Bu beklenen veri uyumu kontrolüdür; gerçek ortamda böyle kayıtlar varsa ilan kimlikleri eşlenmelidir.

Ayrı PostgreSQL'e bağlı gerçek API sürecinde beş ek kontrol grubu geçti: JWT/profil ve ilan arama; rezervasyon/fiyat/bildirim; mesajların zaman+UUID imleciyle sayfalanması; yorum/güven puanı/sürdürülebilirlik; admin moderasyonu ve kiralama geçmişinin korunması. Bildirim ve sorgular gerçek Npgsql/PostgreSQL üzerinde denendi.

## Tekrar çalıştırma

Docker erişimi, Python 3 ve .NET 9 gerekir:

```powershell
dotnet build backend/ShareSpace.sln
python scripts/verify_postgresql_migrations.py
```

Betik postgres:17 ile kendi localhost portunu seçen geçici bir konteyner açar, uygulamanın bağlantı ayarlarını kullanmaz ve finally bloğunda yalnız kendi konteynerini durdurur. Sonuç, log ve yalnız sentetik veri içeren dump `backend/TestResults/postgresql-migrations/` altına yazılır; bu klasör Git tarafından yok sayılır.

Bu sonuçlar üretim veritabanına migration uygulandığı anlamına gelmez. main'e birleştirme bu çalışmanın kapsamına alınmadı.
