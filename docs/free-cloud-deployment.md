# Ücretsiz bulut dağıtımı hazırlığı

Dağıtım kaynağı yalnızca `integration/sharespace`. Main değiştirilmez.

## Backend

Depo kökünden `backend/Dockerfile` ile Docker imajı oluşturulur. API 10000 portuna bağlanır ve root olmayan app kullanıcısıyla çalışır. `/health` canlılık kontrolüdür. Render TLS sonlandırması kullandığından uygulama tarafındaki HTTPS yönlendirmesi yerel geliştirme ortamında tutulur. Canlı URL her zaman HTTPS olmalıdır.

Render Free, Frankfurt bölgesinde .NET API ve görsel karşılaştırma servisi kullanılacak. Free kaynaklar uykuya geçebilir; ilk istekte bekleme/yeniden deneme gerekebilir. Ücretli disk veya Render Postgres oluşturulmaz.

## PostgreSQL

Supabase Free projesine IPv4 session pooler ile bağlanılır. Npgsql bağlantı şablonunda SSL Mode=VerifyFull kullanılır. Veritabanı şifresi ayrı `Database__Password` değişkeninden güvenli biçimde connection string builder'a eklenir; özel karakterleri elle kaçırmak gerekmez. Yeni bulut veritabanı mevcut yerel veriyi kendiliğinden taşımaz.

## Kalıcı fotoğraflar

- `MediaStorage__Provider=Supabase`
- `MediaStorage__Url=<projenin HTTPS URL'si>`
- `MediaStorage__Bucket=sharespace-media`
- `MediaStorage__SecretKey=<yalnızca sunucuda saklanan secret key>`

Bucket özel olmalı; 10 MB dosya limiti ve image/jpeg, image/png, image/webp türleri kullanılmalı. İstemci Supabase sunucu anahtarını almaz. İlan ve profil URL'leri aynı API yollarında kalır; teslim/iade fotoğraflarında katılımcı kontrolü korunur. Görsel karşılaştırma, fotoğrafları storage'dan okuyup karşılaştırma servisine iletir. Yerel geliştirmede varsayılan Local depolama eski dosya konumlarıyla uyumludur.

Ek gerekli gizli değişkenler: `Jwt__Key`, `Database__Password`. JWT anahtarı en az 32 karakter olmalıdır. `ConnectionStrings__ShareSpace` parola içermeyen sunucu/port/database/username/TLS şablonudur. `ImageComparison__BaseUrl`, görsel servisi dağıtılınca gerçek HTTPS adresine ayarlanır. Görsel servisi PORT değişkenini kullanır ve /health sunar.

## Doğrulama durumu

Release derlemesi ve 60 backend testi geçti. Yeni testler depolama anahtarlarının dizin kaçışına kapalı olmasını, özel storage URL'lerini, yeni secret key'in yalnızca apikey başlığında kullanılmasını ve eksik dosya ile kimlik/sunucu hatalarının ayrılmasını doğruluyor. Canlı Supabase upload/download ve Render uçtan uca testleri gizli ayarlar tamamlandıktan sonra yapılmalı. Son kaynakla Docker build tamamlandı. Linux API konteyneri, yalnızca teste ait PostgreSQL ve Docker ağıyla başlatıldı; migration, /health, kayıt ve kategori sorgusu doğrulandı. Geçici test kaynakları temizlendi.

Gizli anahtarlar bu dosyaya, APK'ya ve Git'e eklenmez. Firebase gerçek push ayrı bekleyen aşamadır. Kullanıcının son talimatı uyarınca kurulum tamamlanana kadar telefona APK aktarılmaz.

Görsel karşılaştırma servisi Render Free üzerinde oluşturuldu: https://sharespace-image-comparison.onrender.com . /health HTTPS 200 döndü. API oluşturma formu hazırlanmış durumda; Database__Password ve Jwt__Key tamamlanmadan backend henüz dağıtılmadı. Supabase sunucu anahtarı kullanıcının açık onayıyla yalnızca Render gizli alanına aktarıldı. Anahtar değeri dosyalara/loglara eklenmedi.
