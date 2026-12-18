# İlan formu, gezinme ve bağlantı düzeltmeleri

- İlan başlığındaki uzun örnek ayrı ipucu yapıldı. Kategori açılır listesi genişliğe uyuyor; fiyat ve akıllı fiyat önerisi ayrı satırlarda. Kullanım süresi etiketi kısaltıldı.
- Yapay zekâ asistanı kartı ana sayfanın üstüne, arama alanının önüne taşındı.
- Her Material sayfa aynı hareket kaynağından çizilen dolu renkli arka plan taşıyor. Geçiş sırasında önceki sayfanın yazılarının yeni sayfanın şeffaf zemininden görünmesi önleniyor. Ekran açılışında kısa kayma ve ölçek animasyonu var; hareket azaltma tercihine uyuluyor.
- Mavi vurgular güçlendirildi. Soldan açılan menüde mavi/mor/gri geçişli zemin kullanıldı.
- Geçici bağlantı arızası kayıtlı oturumu silmiyor. Sunucunun açıkça 401/403 döndürmesi oturumu temizliyor. Oturum kontrolüne 8 saniyelik zaman aşımı eklendi.
- Kategoriler yüklenemediğinde ilan formunda hata açıklaması ve tekrar deneme düğmesi gösteriliyor.

Doğrulama: flutter analyze temiz. Mevcut 61 test ve yeni iki bağlantı/oturum testi geçti (toplam 63 ayrı test). Dar 320 piksel ekran ve 1,4 yazı ölçeğiyle ilan formu test edildi; fiyat önerisi alanla çakışmıyor. Son zaman aşımı değişikliğinden sonra ilgili üç test yeniden geçti. ARM64 debug APK derlendi ve mevcut uygulama/veriler silinmeden gerçek telefona adb install -r ile başarıyla kuruldu. Son uygulama süreci log kontrolünde fatal/Flutter hata satırı görülmedi.

Önemli kalan iş: APK hâlâ http://127.0.0.1:5127 üzerinden ADB reverse kullanıyor. USB çıkarıldığında sunucu verilerine erişim henüz sağlanmış değildir. Kullanıcı ücretsiz bulut hesaplarıyla kurulumu yetkilendirdi; Render ve Supabase bağlantıları bekleniyor. Bulut dağıtımı ve gerçek Firebase push henüz tamamlanmadı. Mevcut ayrı test backend/veritabanı korunuyor. Main branch değiştirilmedi.
