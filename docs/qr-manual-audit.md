# QR akışı kontrolü / QR workflow audit

## Türkçe

4 Aralık 2026'daki son demo rezervasyonu PostgreSQL kayıtları, API ve görüntü servisi üzerinden incelendi. Saatler İstanbul yerel saatidir. Ham QR değerleri ve token özetleri bu belgeye veya istemci günlüklerine yazılmadı.

| Adım | Gözlem |
| --- | --- |
| Teslim fotoğrafı | 12:44:19'da kayıtlı |
| Teslim kodu oluşturma | 12:44:27 ve 12:44:47'de iki kullanılmamış kod; 12:44:52'de oluşturulan üçüncü kod kullanılmış |
| Teslim doğrulaması | 12:45:35'te tek teslim kaydı ve tek kiralama başlangıcı |
| İade fotoğrafı | 12:46:33'te kayıtlı |
| İade doğrulaması | 12:47:50'de tek iade kaydı ve kiralama tamamlanması |
| Son durum | `Completed`; yinelenmiş teslim/iade işlem kaydı yok |
| Görüntü servisi | Fotoğraf doğrulama ve karşılaştırma istekleri HTTP 200; kullanıcı da karşılaştırmanın çalıştığını bildirdi |
| Mevcut bağlantı | API erişilebilir, telefonun USB port yönlendirmesi mevcut |

Kodların sunucuda oluşturulmuş olması, kod oluşturma isteklerinin ulaştığını gösterir. İlk iki yanıtın neden kullanıcıya kullanılır bir kod olarak ulaşmadığı bu kayıtlardan kesinleştirilemez: yenileme, geçici bağlantı sorunu ve istemci yanıt işleme hatası birbirinden ayrıştırılamaz. Geçmişteki bağlantı uyarısının kesin nedeni bulunmuş gibi raporlanmamalıdır.

Bulunan somut arayüz eksikliği: kiracının kod gösterme ekranı, eşya sahibinin doğrulamasından sonra sunucu durumunu otomatik okumuyordu. Düzeltme:

- Ekran açık/uygulama etkin ve kod geçerliyken üç saniyede bir durum **okunur**. Kod sona ererken son bir kontrol yapılır; arka planda sorgu atılmaz. Sayfadan çıkınca zamanlayıcı durur.
- Teslim `Active`/`Completed`, iade `Completed` olduğunda kod ekranı kapanır; kiralama ekranında doğrulama mesajı gösterilir.
- “Teslim/İade durumunu kontrol et” ile elle kontrol de yapılabilir. Geçici arka plan kontrol hatası QR'ı silmez.
- Ağ bağlantısı, zaman aşımı ve beklenmeyen QR yanıtı ayrı mesajlar verir. Günlüğe yalnız hata sınıfı yazılır.
- Tarama iptali düğmeyi kilitlemez. Yanlış rezervasyon/işlem kodu doğrulamaya gönderilmez. Sunucu işlemi tamamlayıp yanıt kaybolursa durum okunarak uzlaştırılır.
- Oluşturma/doğrulama POST istekleri otomatik yeniden gönderilmez; durum yoklaması yalnız GET kullanır. QR süresi ve tek kullanımlılık kuralları değişmedi.

7 yeni QR testi ve toplam 28 Flutter testi geçti; analiz temiz. Testler bağlantı/zaman aşımı sonrası kullanıcı tarafından yeniden deneme, bozuk yanıtın ayrıştırılması, otomatik kiracı durum takibi, kayıp doğrulama yanıtı, iptal ve yanlış işlem kodunu kapsar. Backend/görüntü algoritması değiştirilmedi; önceki 18 backend ve 46 Python testi bu düzeltme için yeniden çalıştırılmadı.

Bu rezervasyon tamamlandığından yeni iade fotoğrafı yüklemek için yeni bir demo rezervasyon gerekir. Hasar/değişiklik denemesinde temiz teslim fotoğrafı → teslim QR doğrulaması → işaretli iade fotoğrafı → karşılaştırma sırası izlenir; iade QR'ı en son doğrulanır. Değişiklik testi için çıkarılabilir bir işaret kullanılabilir. Yeni istemci davranışı telefonda bu sırada ayrıca kontrol edilmelidir.

## English

The latest demo reservation from December 4, 2026 was inspected through PostgreSQL, the API and image-service records. Times are local to Istanbul. Raw QR contents and token hashes were not recorded in this document or client logs.

| Step | Observation |
| --- | --- |
| Delivery photo | Recorded at 12:44:19 |
| Delivery-code issuance | Unused codes at 12:44:27 and 12:44:47; the third code issued at 12:44:52 was consumed |
| Delivery verification | One delivery record and one rental start at 12:45:35 |
| Return photo | Recorded at 12:46:33 |
| Return verification | One return record and rental completion at 12:47:50 |
| Final state | `Completed`; no duplicate delivery/return transaction records |
| Image service | Photo validation/comparison returned HTTP 200; the user also reported successful comparison |
| Current connectivity | API accessible and USB port forwarding present |

Server-side issuance proves that the requests arrived. These records do not establish why the first two responses did not become usable codes for the user: renewal, a transient connection issue and client response handling cannot be distinguished retrospectively. The original connection warning's exact cause must not be presented as proven.

The concrete UI gap was that the renter's code screen did not check server state after owner confirmation. Changes:

- Read state every three seconds while the app/screen is active and the code is valid, with a final expiry check. No polling in the background; navigation/disposal stops the timer.
- Close the code screen when delivery reaches `Active`/`Completed`, or return reaches `Completed`; show confirmation on the rental screen.
- Provide a manual status-check button. A transient background read failure does not discard the QR.
- Distinguish network, timeout and invalid QR-response messages. Log exception classes only.
- Scan cancellation leaves controls usable. Wrong reservation/operation codes are not submitted. Lost verification responses are reconciled against committed server state.
- Never automatically repeat issuance/verification POSTs; polling uses GET only. Expiry and single-use rules remain unchanged.

Seven new QR tests and all 28 Flutter tests passed; analysis clean. Tests cover user-triggered retries after connection/timeout failures, malformed responses, renter polling, lost verification responses, cancellation and wrong-operation codes. Backend/image algorithms were unchanged; the previously recorded 18 backend and 46 Python tests were not rerun for this fix.

This rental is completed, so uploading a new return photo requires another demo reservation. For a change/damage trial, use clean delivery photo → delivery QR verification → marked return photo → comparison, verifying the return QR last. A removable mark can be used for the change test. The new client behavior still needs a physical-device walkthrough in this sequence.
