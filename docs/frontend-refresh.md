# ShareSpace arayüz yenilemesi

- Referans görseldeki kompakt yerleşim temel alındı: arama alanı, kısa keşif kartı, kategori seçimleri ve iki sütunlu gerçek ilanlar.
- Kiralamalar, gelen talepler, ilan yönetimi, favoriler ve ayarlar soldan açılan menüye taşındı.
- Alt gezinmede Ana sayfa, Keşfet, Ekle, Mesajlar ve Profil bulunuyor. Mesajlar, mevcut Güven ve iletişim bölümünü açıyor.
- Tüm uygulama rotaları, giriş ve kayıt dahil, ortak mor/mavi/gri hareketli arka plan ve tema kullanıyor. QR beyaz alanı ve kamera görünümü işlevlerine uygun korunuyor.
- Kartlarda basılı tutarken küçülme, renk vurgusu ve dalga efekti var. Standart düğmeler Material dokunma geri bildirimi kullanıyor.
- Hareket azaltma açıkken arka plan hareketi duruyor; uygulama arka plana geçince animasyon duraklıyor.
- Gerçek ilan görseli bulunmuyorsa kategoriye uygun illüstratif ikon gösteriliyor; örnek/fake ilan eklenmedi.

Doğrulama: flutter analyze temiz; tüm 60 Flutter testi geçti; debug APK derlendi. Yeni testler arama/menü erişimi ve kart dokunma davranışını kapsıyor.

Önceki Firebase hazırlığında cihaz kaydının ekran kapanınca silinmesi düzeltildi, tercih kaydı ve açılışta yeniden kayıt eklendi. Bu davranış için testler var; gerçek Firebase push teslimi henüz yapılmadı. Firebase/sunucu kurulumuna frontend isteği nedeniyle ara verildi. APK hâlâ USB test backend adresini kullanıyor, bilgisayar kapalıyken çevrimiçi çalışma henüz tamamlanmadı.
