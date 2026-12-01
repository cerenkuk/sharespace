# PostgreSQL geliştirme kurulumu / PostgreSQL development setup

[Türkçe](#türkçe) | [English](#english)

## Türkçe

### Veri katmanı

Uygulama PostgreSQL’e Npgsql ve EF Core aracılığıyla erişir. SQLite yalnızca hafif ilişkisel testlerde kullanılır; SQLite testlerinin geçmesi PostgreSQL uyumluluğunu tek başına kanıtlamaz.

Sağlanan Compose yapılandırmasında veritabanı ve kullanıcı adı `sharespace` değerindedir. Bilgisayardan erişim portu `55432`, konteyner içindeki PostgreSQL portu `5432`’dir. Böylece bilgisayardaki başka bir `5432` servisiyle çakışma önlenir.

### Docker ile servisleri başlatma

Docker Desktop’ı aç. Aşağıdaki örnekler PowerShell 7 içindir. Depo kökünde yerel parolayı yalnızca ortam değişkenine ver:

```powershell
$env:SHARESPACE_DB_PASSWORD = Read-Host -MaskInput 'Yerel PostgreSQL parolası'
docker compose up -d --build
```

Bu komut PostgreSQL’i ve görüntü karşılaştırma servisini başlatır. Mevcut veritabanı volume’u kullanılıyorsa aynı parola kullanılmalıdır; ortam değişkenini değiştirmek mevcut veritabanının parolasını değiştirmez. Gerçek parolaları Git’e ekleme.

### API bağlantısı

API’yi aynı PowerShell oturumunda, depo kökünden başlat:

```powershell
$connection = [System.Data.Common.DbConnectionStringBuilder]::new()
$connection.ConnectionString = 'Host=127.0.0.1;Port=55432;Database=sharespace;Username=sharespace'
$connection['Password'] = $env:SHARESPACE_DB_PASSWORD
$env:ConnectionStrings__ShareSpace = $connection.ConnectionString
$env:ASPNETCORE_ENVIRONMENT = 'Development'
$env:ASPNETCORE_URLS = 'http://127.0.0.1:5125'
dotnet run --project backend/src/ShareSpace.Api
```

API açılışta EF migration’larını uygular. Yerel kurulumdaki dört migration ve tarih çakışmasını önleyen PostgreSQL kısıtı 28 Kasım 2026’da doğrulanmıştır. Çakışma kısıtı için `btree_gist` eklentisini oluşturma yetkisi gerekir. Eski kayıtlar çakışıyorsa migration bunları silmez; çakışmalar önce çözülmelidir.

Eski SQLite dosyaları korunur ve Git tarafından yok sayılır; verileri otomatik içeri alınmaz. Dört modülü birleştirmeden önce kullanıcı/eşya kimlik türlerini ve migration sorumluluğunu ekipçe netleştir. Kurulu verileri korumak istiyorsan Docker volume’unu silme.

## English

### Persistence

The application accesses PostgreSQL through Npgsql and EF Core. SQLite is used only for lightweight relational tests; passing SQLite tests alone does not establish PostgreSQL compatibility.

The supplied Compose configuration uses `sharespace` for both the database and user name. The host port is `55432`; PostgreSQL inside the container listens on `5432`. This avoids a conflict with another host service on `5432`.

### Starting services with Docker

Open Docker Desktop. The following examples use PowerShell 7. From the repository root, supply the local password through the environment:

```powershell
$env:SHARESPACE_DB_PASSWORD = Read-Host -MaskInput 'Local PostgreSQL password'
docker compose up -d --build
```

This starts PostgreSQL and the image-comparison service. Reuse the same password when using an existing database volume; changing the environment variable does not change the password stored in that database. Never commit real passwords.

### Connecting the API

Start the API from the repository root in the same PowerShell session:

```powershell
$connection = [System.Data.Common.DbConnectionStringBuilder]::new()
$connection.ConnectionString = 'Host=127.0.0.1;Port=55432;Database=sharespace;Username=sharespace'
$connection['Password'] = $env:SHARESPACE_DB_PASSWORD
$env:ConnectionStrings__ShareSpace = $connection.ConnectionString
$env:ASPNETCORE_ENVIRONMENT = 'Development'
$env:ASPNETCORE_URLS = 'http://127.0.0.1:5125'
dotnet run --project backend/src/ShareSpace.Api
```

The API applies EF migrations at startup. The four migrations and the PostgreSQL overlap constraint were verified locally on November 28, 2026. The overlap constraint requires permission to create the `btree_gist` extension. If old records overlap, the migration does not delete them; resolve those conflicts first.

Previous SQLite files are preserved and ignored by Git; their data is not imported automatically. Agree on user/item identifier types and migration ownership before merging the four modules. Do not delete the Docker volume if you need to preserve existing data.
