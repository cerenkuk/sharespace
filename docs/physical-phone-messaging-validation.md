# Gerçek telefon: mesajlaşma ve bildirim testi

Tarih: 18 Aralık 2026. Cihaz: OPPO CPH2205 / Android 13. Uygulama: ShareSpace Test. USB ile ayrı yerel API ve PostgreSQL test veritabanı kullanıldı; iki sentetik kullanıcı arasında test yapıldı. Karşı taraf API istemcisiydi, ikinci fiziksel telefon kullanılmadı.

## Başarılı kontroller

- Telefonda Güven ve iletişim > Sohbetler üzerinden gerçek test eşya sahibiyle sohbet açıldı.
- Telefon arayüzünden gönderilen mesaj, eşya sahibinin sohbet geçmişinde API üzerinden doğrulandı.
- Sohbet açıkken eşya sahibi hesabından API ile yanıt gönderildi. Yanıt, telefonda yenile düğmesine basılmadan göründü.
- Yanıt için alıcıya tam bir yeni uygulama içi bildirim kaydedildi.
- Bildirimler ekranında yeni mesaj, kiralama onayı, teslim ve iade bildirimleri görüntülendi.
- Yeni mesaj bildirimine dokununca satır okundu durumuna geçti; API üzerinden readAt değerinin kaydedildiği doğrulandı.
- Aynı messageId ve içerikle tekrar gönderim aynı mesajı döndürdü; ikinci bildirim oluşturmadı.
- Kontrol edilen uygulama süreci loglarında Unhandled Exception, FATAL EXCEPTION, RenderFlex overflowed veya Flutter ERROR kaydı bulunmadı. Bu kontrol bütün olası hata senaryolarını kapsamaz.

## Açık kalanlar

- Bildirim çubuğuna / kilit ekranına Firebase push: bu APK COMMUNITY_FIREBASE etkin olmadan derlendi ve Firebase teslim yapılandırması hazır değil. Etkinleştir düğmesi, uygulama içi bildirimlerin kullanılabileceğini belirten beklenen açıklamayı gösterdi. Dış push teslimi başarılı sayılmadı.
- İki gerçek cihazla eş zamanlı kullanım, arka planda/uygulama kapalıyken push ve bağlantı kesilip gelme senaryoları ayrıca denenmeli.
- Kamera ile QR okutma, kullanıcının isteğiyle ikinci telefon bulunana kadar ertelendi.

Bu kontrolde uygulama kodunda değişiklik gerekmedi. APK önceki telefon testiyle aynı. Kimlik bilgileri, JWT, cihaz seri numarası ve özel fotoğraflar rapora dahil edilmedi.
