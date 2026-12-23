# Asistan, renkler ve fotoğraflı demo ilanlar

- Ana sayfada dokunulabilir Yapay zekâ asistanı kartı var; mevcut ihtiyaç asistanını açıyor. Sol menü kısayolu da korunuyor.
- Başlangıç arka planı mor/griyle renklendirildi, hareketli mavi vurgular güçlendirildi. Varsayılan rota geçişinin yerine ortak arka planı kapatmayan kısa kayma geçişi konuldu. Hareket azaltma tercihine uyuluyor.
- Güven ve iletişim menüsü, sohbet listesi, değerlendirmeler, bildirimler ve diğer veri sayfaları çerçeveli kartlar kullanıyor. Mesaj balonlarına da çerçeve eklendi; dokunma geri bildirimlerinin kart üzerinde görünmesi sağlandı.
- Üç gerçek fotoğraflı demo ilan yalnızca ayrı yerel telefon test veritabanına eklendi: kamp çadırı, fotoğraf makinesi, elektrikli bisiklet. İlan başlıklarında Demo, açıklamalarda temsilî fotoğraf ve demo bilgisi var. Ana sayfa kartlarında ayrıca demo etiketi gösteriliyor.
- İlan ekleme/düzenleme ekranından dönünce ana sayfa ilanları yeniden alıyor.

## Demo verisini yeniden hazırlama

Fotoğraflar `demo/images`, kaynak ve lisans bağlantıları `demo/photo-credits.json` içindedir. `scripts/seed_local_demo.py` kendiliğinden çalışmaz, yalnızca localhost API adreslerini kabul eder. Ayrı test veritabanına bağlı yerel API ve mevcut test eşya sahibi hesabıyla çalıştırılmalıdır:

```powershell
$env:SHARESPACE_DEMO_PASSWORD = '<test hesabı şifresi>'
python scripts/seed_local_demo.py --api http://127.0.0.1:5125 --email '<test hesabı e-postası>'
Remove-Item Env:SHARESPACE_DEMO_PASSWORD
```

Aynı test hesabında tekrar çalıştırıldığında mevcut demo ilanları/fotoğrafları yeniden oluşturmaz. Gerçek kullanıcılara ait hesap/veri yerine ayrı test veritabanı kullanın.

## Doğrulama

Flutter analizi temiz; 60 Flutter testi geçti. Ana sayfa kartından asistan ekranına ulaşılması test edildi. Demo ekleme ikinci kez çalıştırılıp üç ilan olduğu doğrulandı. Üç fotoğraf URL'si JPEG/HTTP 200 döndü. İhtiyaç asistanı çadır sorgusunda fotoğraflı demo çadırı önerdi. APK derlendi.

Firebase gerçek push ve bilgisayardan bağımsız sunucu kurulumu bu frontend çalışmasının parçası değildir; önceki aşamadaki bekleyen işler olarak duruyor.

Telefon kurulumu: hem evrensel debug APK hem ARM64 debug APK Android tarafından INSTALL_FAILED_INSUFFICIENT_STORAGE ile reddedildi. Cihazda sorgulandığında yaklaşık 695 MB boş alan vardı. Kullanıcı dosyası/uygulaması silinmedi. Yer açıldıktan sonra ARM64 APK tekrar kurulmalı; yeni sürümün fiziksel telefondaki görünümü henüz doğrulanmadı. Test veritabanındaki fotoğraflı ilanlar hazırdır.
