# Modül devir belgesi / Module handoff

[Türkçe](#türkçe) | [English](#english)

## Türkçe

Bu belge mevcut davranışı, kalan entegrasyonu ve tarihli geliştirme/test kayıtlarını birlikte içerir. Eski bölümlerdeki test sayıları o tarihteki durumu gösterir. Son kaydedilen doğrulamalar: **18 backend**, **38 Flutter**, **46 Python** testi. Son QR düzeltmesinde Flutter testleri yeniden çalıştırıldı; backend ve Python sayıları önceki doğrulamalardır.

### Uygulanan geliştirme akışı

Flutter uygulaması rezervasyon oluşturur, listeler, iptal eder ve demo eşya sahibi taleplerini gösterir. Onaylı rezervasyonlarda beş dakika geçerli, tek kullanımlık teslim QR’ı oluşturulabilir ve teslim fotoğrafı yüklenebilir. QR doğrulandığında durum `Active` olur. Aktif kiralamalarda iade fotoğrafı, hasar bildirimi ve görsel karşılaştırma kullanılabilir; iade QR’ı doğrulanınca durum `Completed` olur. Yaşam döngüsü kayıtları, fotoğraf metaverileri ve bildirimler EF Core/PostgreSQL üzerinden saklanır.

`/api/demo/*` uçlarının tamamı `Development` dışında 404 döndürür. Sabit demo eşya/kiracı kimlikleri kullanılır; gerçek kimlik doğrulaması veya ilan sahibi yetkilendirmesi sağlanmaz. Bu geliştirme API’si açık internete sunulmamalıdır.

### Yerel servisler ve fotoğraf saklama

- API: `http://localhost:5125`.
- Android emülatörünün bilgisayara erişim adresi: `http://10.0.2.2:5125`.
- PostgreSQL bilgisayar portu: `55432`; konteyner portu: `5432`.
- Görüntü karşılaştırma servisi: `http://localhost:8001`.
- `docker compose up -d --build`, karşılaştırma servisini ve PostgreSQL’i başlatır.
- `SHARESPACE_DB_PASSWORD` kabuk ortamından verilmelidir; parolalar Git’e eklenmemelidir.
- API, `ConnectionStrings__ShareSpace` ortam değişkeniyle başlatılır.
- API açılışta EF migration’larını uygular. Mevcut veriler eklemeli migration’larla korunur.
- Tarih çakışma kısıtı, PostgreSQL `btree_gist` eklentisini oluşturma yetkisi gerektirir. Eski veriler çakışıyorsa kısıt uygulanmadan önce bunlar çözülmelidir. Migration çakışan kayıtları silmek yerine hata verir.

Görseller web kökünün dışında, API’nin `uploads/` klasöründe üretilmiş dosya adlarıyla saklanır. Demo JPEG/PNG ve en fazla 10 MB dosya kabul eder. Saklamadan önce Python doğrulama ucu görseli çözer ve boyutları kontrol eder: en kısa kenar en az 64 piksel, toplam en fazla 30 milyon piksel. Fotoğraf yüklemek için görüntü servisi çalışıyor olmalıdır. Üretim entegrasyonunda yetkili dosya erişimi, saklama süresi politikası ve yedekleme gerekir.

### Diğer branch’leri gerektiren entegrasyon

Demo kimliklerini doğrulanmış JWT bilgilerinden gelen aktörle değiştir. İlan sahibini istemcinin gönderdiği bir kimlikten değil, ilan modülünden bul. Okuma ve durum değiştirme işlemlerini ilgili kiracı/ilan sahibiyle sınırla. Kullanıcı/eşya kimlik türlerini, ilan sahibi izinlerini, ortak veritabanı bağlamını ve migration sorumluluğunu ekipçe kararlaştır. Mevcut rezervasyon uçları üretim kullanımı öncesinde bu yetkilendirmeye bağlanmalıdır.

FCM/SignalR dördüncü kişinin entegrasyon alanıdır. Rezervasyon kararları ve teslim/iade olayları, üzerinde anlaşılan bildirim sözleşmeleriyle yayımlanmalıdır.

### Görüntü karşılaştırmasının sınırları

ORB/RANSAC, ayırt edici ayrıntısı olan görselleri hizalar; SSIM ortak alandaki görsel farkları ölçer. Düşük doku, çekim açısı, ışık, hareket eden arka plan veya eşyanın örtülmesi belirsiz/yanlış pozitif sonuç üretebilir. Kırmızı kutular insan incelemesine destek içindir; servis sorumluluk kararı vermez veya depozito kesmez. Doğruluk iddiasından önce kontrollü çekim ve etiketli değerlendirme kümesi gerekir. Sonraki tarihli bölümler ışık düzeltmesi ve alternatif hizalama geliştirmelerini açıklar.

### Manuel test paketi — kısmen tamamlandı

1. Mobilde oluşturma, ret/onay, iptal ve yeniden rezervasyon akışları.
2. Durum `Approved` iken teslim fotoğrafı çekme. Kiracı tarafında QR’ı bir ekranda gösterme; `Gelen talepler` ekranında aynı kaydın kodunu diğer cihazla bir kez okutma.
3. `Active`, `DeliveryRecord` ve `RentalTransaction` kayıtlarını doğrulama; kullanılmış QR’ı reddetme.
4. İade fotoğrafı, hasar bildirimi ve eşleştirilmiş fotoğrafları karşılaştırma.
5. İade QR’ı için iki ekranlı akışı tekrarlama; `Completed` ve `ReturnRecord` kaydını doğrulama.
6. Süresi dolmuş/geçersiz QR, reddedilmiş kamera izni, çevrimdışı API, kapalı görüntü servisi, geçersiz ve büyük fotoğraf yükleme kontrolleri.
7. Gerçek Android telefonda tekrar; iOS derlemesi için macOS/Xcode.

QR kamera testi, kodu gösteren ikinci bir ekran gerektirir. Geliştirme kimliği tek bir demo tarafını taklit eder; gerçek iki taraflı yetkilendirme değildir. Güncel kiracı ekranı `Kiralamalarım ve fotoğraflarım` adıyla açılır.

### İlk doğrulama kaydı — 28 Kasım 2026

- O aşamada backend’de 13, Flutter’da 3, görüntü servisinde 5 test geçmiştir. Backend testleri kalıcı teslim/iade ve QR tekrar kullanımını; Flutter testleri formu ve HTTP istek/çakışma davranışını; görüntü testleri aynı/değişmiş/dokusuz/geçersiz/geçerli görselleri kapsıyordu.
- Dart analizinde sorun bulunmadı.
- Windows Flutter/Android SDK araçlarıyla Android debug APK derlendi: `mobile/build/app/outputs/flutter-apk/app-debug.apk`.
- OPPO Reno5 Lite / Android 13 üzerinde kamera, fotoğraf yükleme, teslim QR’ı ve iade QR’ı manuel denendi.
- iOS platform dosyaları ve kamera/fotoğraf kullanım açıklamaları eklendi. Windows’ta iOS derlemesi yapılmadı; macOS/Xcode gerekir.
- Dört PostgreSQL migration’ı ve çakışma kısıtı yerel konteynerde doğrulandı.
- Canlı API/PostgreSQL/FastAPI kontrolünde oluşturma, onay, teslim fotoğrafı, tek kullanımlık teslim QR’ı, iade fotoğrafı, hasar bildirimi, karşılaştırma ve iade QR’ı tamamlandı. `Completed`, teslim/iade kayıtları ve kapanmış kiralama işlemi saklandı. Geçersiz JPEG verisi reddedildi.
- Aynı eşya/tarihlere eşzamanlı iki istek 201 ve 409 döndürdü.
- Telefonda tamamlanma sonrasında teslim/iade fotoğraflarının ve hasar açıklamalarının korunduğu doğrulandı.
- Başka rezervasyona ait canlı QR isteği kayıt değiştirmeden 404 ile reddedildi. Otomatik testlerde tekrar kullanım, süre aşımı, yanlış kullanıcı, amaç ve token kontrol edildi; o aşamadaki 13/3/5 test yeniden geçti.
- Doğrulama yanıtı alınamazsa güncel durum kontrol edilerek sunucuda bitmiş işlemin yanlışlıkla başarısız gösterilmesi azaltıldı. Geçersiz QR içeriği gönderilmeden reddedilir. Önceki telefon hata mesajının kesin nedeni belirlenemedi; `Completed` durumu ayrıca doğrulandı.
- USB/hata ayıklama oturumu yeniden bağlandığında `adb reverse tcp:5125 tcp:5125` gerekir. QR bağlantı hataları bağlantı sorunu olarak açıklanır.
- Hasarsız mouse fotoğraflarında el/arka plan farklılıkları işaretlendi. Seçili alan geliştirmesi bu etkiyi azaltmayı hedefler; gerçek, etiketli sahnelerde doğruluk ölçümü hâlâ gereklidir.

### Seçili alanla karşılaştırma — 28 Kasım 2026

- Flutter, her fotoğrafta eşyanın çevresine dikdörtgen çizdirir. Normalize koordinatlar ekran boşluklarını değil, görüntüyü esas alır. Ters yönde ve sınır dışına sürükleme desteklenir. İki görselde aynı yüzün tamamı seçilmelidir; el ve arka plan mümkün olduğunca dışarıda kalmalıdır.
- `POST /api/demo/evidence/{reservationId}/compare`, isteğe bağlı JSON gövdesinde `beforePhotoId`, `afterPhotoId`, `before`, `after` alanlarını kabul eder. Bölgeler [0,1] aralığındaki `x`, `y`, `width`, `height` değerlerini kullanır. Gövdesiz istek eski tüm-görsel karşılaştırmasını korur; Flutter iki kimliği ve bölgeleri gönderir.
- API sınırları ve en güncel fotoğraf kimliklerini denetler; eski seçim 409 döndürür. Bölgeler Python’a `before_region` / `after_region` multipart JSON alanlarıyla aktarılır. Python, görseli en uzun kenar 1200 olacak şekilde küçülttükten sonra en az 64 piksellik kenar ister. Asıl fotoğraflar değişmez; bu özellik için veritabanı migration’ı gerekmez.
- ORB/RANSAC seçilen alanlarda çalışır. Eşleşme dağılımı, izdüşüm geometrisi ve ortak alan denetlenir. İlk sürümde küçük genel pozlama farkları düzeltiliyor, büyük ışık/sahne değişimleri `inconclusive` oluyordu. Büyük gerçek hasar da belirsizliğe yol açabilir; hasarsız sayılmaz.
- `boxes`, `imageWidth`, `imageHeight` kırpılmış teslim görüntüsünün koordinat sistemindedir. `annotatedImageBase64`, hizalanmış kırpılmış iade görüntüsüdür. `comparisonScope=selected_regions` başarılı seçili-alan sonucunu belirtir.
- Bu, kullanıcı destekli alan seçimidir; otomatik eşya segmentasyonu değildir. Dikdörtgen içinde kalan el/arka plan yanlış pozitif üretebilir. Benzerlik değeri kalibre edilmiş hasar olasılığı değildir.
- Bu aşamada 18 backend, 5 Flutter ve 13 Python testi geçti; Dart analizi temizdi. Arka plan değişimi, eşya değişikliğinin korunması, bağımsız kırpmalar, pozlama, büyük farklar, geçersiz/küçük bölgeler, koordinatlar ve eski fotoğraf kimlikleri denendi.
- Canlı API/PostgreSQL/Python zincirinde seçili karşılaştırma ve 400/409 yolları doğrulandı. Gerçek multipart isteği sentetik arka plan farkını dışarıda bıraktı. Mouse çiftindeki bir deneme kırpması güvenilmez kutular yerine `localized_matches` verdi. Bu aşamada yeni seçicinin telefon doğrulaması henüz bekliyordu.
- Kaynak: [OpenCV özellik eşleştirme ve homografi](https://docs.opencv.org/4.x/d7/dff/tutorial_feature_homography.html).

### Mobil kullanılabilirlik — 28 Kasım 2026

- Lacivert/lavanta tema, geçişli ana kart, ortak kartlar, başarı/bekleme/hata renkleri, Türkçe durumlar ve okunabilir tarihler eklendi. Resmî Flutter yerelleştirmesi takvim ve sistem iletişim kutularını da Türkçeleştirir.
- Ana ekran kiracı işlemlerini (`Kiralamalarım ve fotoğraflarım`) ve eşya sahibi demosunu (`Gelen talepler ve QR okutma`) ayırır. Eşya hâlâ demo kaydıdır; gerçek ilan bilgisi ekip entegrasyonunu gerektirir.
- Kiralama kartları doğrudan fotoğraf/işlem sayfasını açar. Devam edenleri filtreleme, ayrı rezervasyon detayı ve iptal eylemi vardır.
- İşlem sayfasında son teslim/iade önizlemeleri, süreç adımları, karşılaştırma ve ayrı QR kartı bulunur. Not/geçmiş bölümleri açılıp kapanır. İade aşaması gelmeden karşılaştırma gösterilmez. İlgili fotoğraf yoksa kiracının QR gösterme düğmesi kapalıdır; bu arayüz kuralı backend’de zorunlu fotoğraf politikası uygulandığı anlamına gelmez.
- QR ekranları kiracının kod göstermesiyle eşya sahibinin kamerayla okutmasını ayırır. Okutmadan önce güncel rezervasyon alınır; sonuç mesajı gösterilir. Tamamlanmış kayıtta QR eylemi yoktur. Gerçek JWT rol yetkilendirmesi henüz yoktur.
- Seçim dışında kalan alan koyulaştırılır; temizleme ve sade açıklamalar vardır. Sonuca otomatik kaydırılır. Fotoğraf seçimi iptal edildiğinde yanlış başarı mesajı artık gösterilmez.
- O aşamada 7 Flutter testi geçti; dar ekran/büyük yazıda notlara erişim ve fotoğraf öncesi kapalı QR kapsandı. Analiz temizdi. APK derlenip telefona kuruldu. Kullanıcının o sırada gönderdiği QR ekran görüntüsünden karşılaştırma doğruluğu sonucu çıkarılmadı.

### Yaygın farklarda kalite kontrolü — 28 Kasım 2026

- Sonraki gerçek karşılaştırma görüntüsünde tüm mouse seçilmesine rağmen kenar, tekerlek ve parlak yüzey kutuları oluştu. Alan seçimi tek başına eğri/parlak eşya için tek homografiyi yeterli kılmaz.
- Bir kutu kırpmanın %60’ından fazlasını kapsıyorsa veya 3×3 ızgaranın en az altı hücresinde geçerli piksellerin %10’undan fazlası değişiyorsa sonuç `inconclusive` / `distributed_differences` olur; kırmızı kutulu görsel döndürülmez. Bu temkinli mühendislik kuralıdır, kalibre edilmiş sınıflandırıcı değildir.
- Büyük veya çok sayıda gerçek hasar da bu kontrolü tetikleyebilir. Arayüz elle inceleme ister; belirsizlik hasarsızlık sayılmaz.
- O aşamada 15 Python testi geçti. İnce kenar ve yaygın değişiklikler belirsiz kalırken yerel değişiklikler işaretlenebiliyordu.
- Eski mouse çiftinde tüm eşyayı kapsayan 16 kırpma denendi: önce kutu üreten 11 sonuç belirsiz oldu; dördü zaten dar eşleşme, biri büyük sahne farkı nedeniyle belirsizdi. Bunlar yaklaşık kırpmalardı; telefondaki kesin seçim kaydedilmemişti. Tek çiftteki bu gözlem bir doğruluk oranı veya etiketli veri kümesi değildir.
- Gerçek kullanıcı fotoğrafları depo dışında tutuldu, Git’e eklenmedi.

### Işığa daha dayanıklı yüzey karşılaştırması — 28 Kasım 2026

- `photometry.py`, ortak geçerli piksellerde normalize evrişim kullanarak iki göreli ölçekte log-yoğunluğun yavaş değişen aydınlatmasını azaltır. Sağlam tek genel kontrast ölçeği gamma farkını azaltır. Yerel izleri korumak için piksel bazında şekil/yoğunluk dönüşümü uydurulmaz.
- CLAHE özellik eşleştirmesini destekler. Aday bölgeler için hem normalize yapısal fark hem yerel ayrıntı kontrastı gerekir. İnce çizikleri korumak için kontur alanı/açma filtresi yerine bağlı piksel bileşenleri kullanılır.
- Çok karanlık/parlak piksellerde büyük değişim `lost_surface_detail` üretir; kayıp görüntü bilgisi yeniden oluşturulamaz. Dağılım, ortak alan, geometri ve yaygın fark kontrolleri korunur.
- Başarılı sonuçta `comparisonMethod=multiscale_log_structure_v1` bulunur. `similarity` normalize yapıyı, `rawSimilarity` düzeltilmemiş gri SSIM’i ölçer. Bunlar hasar olasılığı değildir; yöntem sürümleri arasında eşdeğer kabul edilmemelidir.
- O aşamada 20 Python testi geçti: pozlama, yumuşak gölge/parlak alan, gamma, 2/3 piksellik çizgiler, 25 piksellik koyu yama ve aşırı pozlama. Sentetik izler gerçek fiziksel çizik başarısını kanıtlamaz.
- Üretilmiş bir doku ve kırpılmış gerçek mouse fotoğrafında, dört sentetik ışık dönüşümüyle kutusuz karşılaştırma 5/8’den 8/8’e; yapay çizik yakalama 6/8’den 8/8’e çıktı. Bunlar yerel regresyon sayılarıdır; genel doğruluk oranı değildir. Daha geniş etiketli değerlendirme gerekir.
- İlk iki bağımsız mouse çekiminin deneme kırpması hâlâ `distributed_differences` verir. Işık işleme gelişti; çekim açısı/eğri yüzey hizalaması çözülmüş değildir. Güçlü yansıma, keskin gölge, yumuşak lekeler ve yalnız renk değişimi önemli sınırlardır. Kutusuz sonuç hasarsızlık kararı değildir.
- Docker yeni modülü içerir. Veritabanı/kimlik bilgisi değişikliği veya dış AI servisi eklenmedi.
- Kaynak: [MIT Computational Photography — aydınlatma etkileri](https://people.csail.mit.edu/fredo/comp-photo-book/08-single-image-computational-photography-09-illumination-related-effects-in-a-single-image.html).

### QR hata mesajı takibi — 28 Kasım 2026

- Bildirilen doğrulama hatasından sonra salt okunur kontrolde en yeni demo rezervasyonun `Active` ve teslim kodunun yerel saatle 22:34’te kullanılmış olduğu görüldü. Teslim saklanmıştı; arayüz mesajının kesin nedeni belirlenemedi. Tanılama sırasında durum elle değiştirilmedi.
- QR çağrıları 404 kayıt bulunamadı, 400 geçersiz içerik ve 409 kullanılmış/süresi dolmuş/durum değişmiş yanıtlarını ayrı Türkçe açıklamalarla gösterir. `ReservationApiException.statusCode`, QR içeriğini göstermeden HTTP kodunu korur. Doğrulama sonrası durum uzlaştırması sürer.
- 404/409 mesaj kontrolleri dahil 9 Flutter testi geçti; analiz temizdi.

### Düşük dokulu yüzeylerde hizalama — 28 Kasım 2026

- Yeni, sabit arka planlı mouse çifti önceki elde çekilen çiftten farklıdır ve ayrı incelenmiştir. İki fotoğraf da kendisiyle karşılaştırılınca kutu üretmez. Yeni bağımsız çiftin yaklaşık tüm-eşya kırpmalarında genel görünüm güçlü biçimde eşleşse de yüzey farkları sürer.
- `alignment.py` ORB/RANSAC’ı korur. Özellikler yetersiz veya dar bir yerdeyse yalnız seçili-alan isteklerinde affine ECC denenir. Korelasyon en az 0.97 olmalı; yoğunluk değişimi, sınırlı ölçek/eğme/öteleme ve ortak alan kontrolleri geçmelidir. Alternatif hizalamada normalize SSIM ortalaması en az 0.96 olmalıdır; aksi halde `surface_alignment_uncertain` döner. Eşikler kalibre edilmiş güven/doğruluk değil, mühendislik kontrolleridir.
- Yerel şekil bozma uydurulmaz. Testteki yeni izin genel affine hizalamayla silinmediği kontrol edilir.
- Tüm-alan ECC görünüm benzerliğini desteklerken yüzey sonucu belirsizse `overallAppearance=similar`, genel görünümle hasar değerlendirme yeterliliğini ayırır. Kimlik veya hasarsızlık kararı değildir.
- Flutter, dar eşleşmenin küçük alan seçildiği anlamına gelmediğini açıklar. Belirsiz sonuçlarda tekrar alan seçtirmek yerine mevcut fotoğraf önizlemelerine yönlendirir. Benzer genel görünümün ayrı başlığı vardır.
- O aşamada 25 Python testi geçti: aynı düşük dokulu şekil, öteleme/pozlama, yeni izi koruma, tek renk/ilgisiz görüntüyü reddetme ve ışık testleri. Docker `alignment.py` dosyasını içerir.
- Gerçek fotoğraf kontrolleri yaklaşık kırpma kullandı; telefondaki kesin koordinatlar kaydedilmemişti. Bağımsız çekimlerde yüzey değerlendirmesi sınırlı kalır.
- Kaynak: [OpenCV ECC hizalama](https://legacy-docs.opencv.org/4.x/dc/d6b/group__video__track.html).

### Tekrarlanabilir değerlendirme — 1 Aralık 2026

Biçim örneği: `services/image-comparison/evaluation.example.json`. Gerçek fotoğrafları ve çalışma manifestini depo dışında sakla. Fotoğraf yolları manifestin klasörüne göre çözülür. Etiketler kullanıcı tarafından `unchanged`, `changed` veya `unlabeled` olarak verilir. İsteğe bağlı `beforeRegion` / `afterRegion`, servisle aynı normalize koordinat sözleşmesini kullanır.

Görüntü servisi klasöründen çalıştır:

```text
python evaluate.py --manifest C:/path/to/dataset.json --output C:/path/to/report.json
```

Rapor; tamamlanan karşılaştırma, belirsiz sonuç, giriş hatası, değişmemiş çiftte aday var/yok ve değişmiş çiftte aday var/yok sayılarını ayırır. Belirsiz çift başarılı değişmemiş karşılaştırma sayılmaz. Adayın varlığı yalnız çift düzeyinde bir gözlemdir; doğru hasar konumu veya gerçek hasar doğruluğu kanıtı değildir. Eksik dosya sıfırdan farklı çıkış kodu üretir; temiz sonuç sayılmaz. Rapor görsel verisini ve dosya yollarını içermez.

28 Python testi geçti; ölçüm sayacı bütünlüğü de denetlendi. Kaydedilmiş mouse fotoğraflarının üç durumlu yerel raporunda iki kendisiyle karşılaştırma kutusuz, bir bağımsız çift belirsizdir. `unchanged` etiketi kullanıcının beyanıdır; bağımsız ölçülmüş gerçeklik değildir. Arka plan ayırma ve toleranslı kenar denemeleri bu çifti güvenilir biçimde çözmediği için uygulamaya eklenmedi; yayımlanan algoritma bu deneylerle değiştirilmedi.

### 1 Aralık 2026: yönlendirmeli çekim

- İade kamerası son teslim fotoğrafını ayarlanabilir saydamlıkla gösterir. Çekim yönü ve merkez kırpma oranı referansa uyar; referans fotoğrafa işlenmez. İnceleme ve yeniden çekim sonrası kullanıcı onayıyla yüklenir. Galeri korunur.
- `guided_capture_page.dart` kamera yaşam döngüsü, izin/hata ve önizleme akışını; `guided_photo.dart` EXIF yönü, merkez kırpma ve JPEG hazırlığını yönetir. Backend sözleşmesi/veritabanı değişmedi.
- Analiz temiz, 15 Flutter testi geçti; Android APK derlendi ve OPPO'ya yüklendi. Gerçek çekim kontrolü kullanıcıyla sıradaki adımdır. iOS test edilmedi.
- Eski fotoğraf çiftinde ışık/açı kaynaklı yanlış farklar çözülmüş değildir. Yerel deneylerde optik akış, yama karşılaştırması ve algısal özellikler güvenilir ayrım sağlamadı; deney kodları/model uygulamaya eklenmedi. Yeni çekim rehberi hasar sınıflandırma garantisi değildir.

### 1 Aralık 2026: sabit fotoğraf regresyon kümesi

Yerel küme 24 yapay kontrol ve iki gerçek fotoğraf çiftinin dört kırpma/tüm-alan senaryosunu içerir. Yapay kontrollerde 12 değişikliksiz örnek kutusuz, 12 çizgili örnek kutulu sonuçlandı. Gerçek çekim senaryolarının üçü belirsiz; eski değişikliksiz çiftin tüm-alan sonucu 14 yanlış aday kutu verdi. Yeni çift etiketsizdir. Bunlar genel doğruluk ölçümü değildir. 32 Python testi geçti; hizalama algoritması değişmedi. Üretim komutları ve sınırlamalar [servis belgesinde](../services/image-comparison/README.md). Kişisel görseller Git'e eklenmedi.

### 1 Aralık 2026: çift taraflı destek ve SIFT

Hizalamada iki fotoğrafın da nokta yayılımı doğrulanır; en az 12 RANSAC iç noktası gerekir. ORB yetersizse karşılıklı eşleşmeli SIFT denenir. 0,35 ölçek/40° kontrollü dönüş ve yapay çizgi koruması dahil 37 Python testi geçti. 24 yerel yapay kontrolün sonucu aynı kaldı. Eski tüm-alan çiftindeki 14 yanlış kutu artık belirsiz sonuçtur; gerçek çiftlerin dört senaryosu da hâlâ belirsizdir. Bu değişiklik mouse karşılaştırmasının çözüldüğü anlamına gelmez. Fotoğraflar ve raporlar depo dışındadır. API sözleşmesi ve mobil uygulama değişmedi.

### 1 Aralık 2026: yan yana insan incelemesi

`photo_review_page.dart`, son teslim/iade çiftini tarihleriyle gösterir. Ayrı yakınlaştırma/kaydırma (1–8×), yan yana/alt alta düzen, sıfırlama ve yükleme hatasında yeniden deneme vardır. `rental_evidence_page.dart` üzerindeki “Yan yana incele” ve belirsiz sonuçtaki “Fotoğrafları incele” buraya bağlanır. Kullanıcı fotoğrafları gözle inceler; bu özellik hizalama sorununu çözmüş veya hasar tespit etmiş sayılmaz. Saklanan görseller, durum ve API sözleşmesi değişmez. Analiz temiz, 17 Flutter testi geçti. Yeni ekranın telefonda yakınlaştırma hareketiyle kullanıcı kontrolü sıradaki adımdır.

### 1 Aralık 2026: görünür yakınlaştırma düğmeleri

Yan yana incelemede tek dokunmanın büyütmediği geri bildirimi üzerine her fotoğrafa + / − düğmeleri, anlık büyütme oranı ve çift dokunarak büyütme/sıfırlama eklendi. Merkezdeki ayrıntı korunarak 1–8× aralığı uygulanır; iki görüntü bağımsız kalır. En son fotoğraf çiftinin ekrana bağlanması, düğmeyle büyütme, çift dokunma, küçültme ve sıfırlama dahil 18 Flutter testi geçti; analiz temiz.

### 1 Aralık 2026: LightGlue / LoFTR çevrimdışı deneyi

`benchmark_learned.py`, sürümü ve özeti sabitlenmiş yerel ağırlıklarla tekrar çalıştırılabilir karşılaştırma sağlar. LightGlue 24 yapay kontrolü korudu, dört gerçek senaryonun tamamı belirsiz kaldı. LoFTR dört gerçek senaryoda bir yanlış aday sonucu (15 kutu) ve üç belirsiz sonuç verdi. Modeller üretim yoluna alınmadı; mobil uygulama değişmedi. Kullanıcı yalnızca hasarsız örneklerin bulunduğunu belirtti; gerçek hasar başarısı doğrulanamaz. 40 Python testi geçti. Model, özel görsel ve ham raporlar depo dışında kaldı. Kurulum/kullanım [servis belgesinde](../services/image-comparison/README.md).

### 4 Aralık 2026: kitap kapağı doğrulaması

Kullanıcının yeni kitap fotoğraf çifti yerel test setine eklendi. Seçili alan/tüm görüntü yanlış adayları mevcut yolda 4/9, LightGlue'da 9/7 ve LoFTR'da 2/11 oldu. Mevcut yol 24 ek yapay kontrolü korudu; gerçek çiftte hiçbir yöntem kutusuz sonuç vermedi. Bu çalışma algoritmayı veya mobil uygulamayı değiştirmedi; kod testleri yeniden çalıştırılmadı. Fotoğraflar yerelde kaldı. Ayrıntılar [kitap değerlendirmesinde](book-comparison-evaluation.md).

### 4 Aralık 2026: enerji korumalı yapı tutarlılığı

`photometry.coherent_candidates` yerel faz ve enerji dengesini birlikte kontrol eder. `app.py` tüm sahne belirsizliği kararlarını ilk fark maskesinde tutar; yeterince gözlenmeyen kenarları `uncertainBoxes` alanında turuncu işaretler. `comparison_feedback.dart` bu alanları hasarsız sonuç gibi sunmaz; değerlendirme aracı `uncertainOnly` sayar. Yeni paket, veritabanı göçü veya öğrenilmiş model gerektirmez.

Kitabın sabit seçili alanında 4 kırmızı aday yerine 0 kırmızı + 1 turuncu; tüm görüntüde 9 yerine 1 kırmızı + 2 turuncu kaldı. 48 yapay kontrol korundu; farklı iki kitap çekimine eklenen 6 koyu/açık çizginin hedef noktaları işaretlendi. Bir çizgili örnekte ek yanlış aday kalır. Mouse hâlâ belirsizdir; gerçek hasar başarısı doğrulanmış değildir. 46 Python / 21 Flutter testi ve yerel HTTP kontrolü geçti. Servisler güncellendi, APK derlendi. Alan/kapsama tanımları ve sınırlamalar [servis belgesinde](../services/image-comparison/README.md).

### 4 Aralık 2026: QR akışının kayıtlarla kontrolü

Son demo kaydında tek teslim ve tek iade doğrulaması, iki fotoğraf ve tamamlanmış kiralama doğrulandı. İlk iki teslim kodu kullanılmamış; üçüncü kullanılmış. Geçmiş bağlantı uyarısının kesin nedeni kayıtlardan belirlenemedi. Kiracı QR ekranındaki eksik sunucu durum takibi eklendi; üç saniyelik etkin-ekran GET kontrolü, elle kontrol, doğru hata türü mesajı ve geri dönüşte doğrulama bildirimi var. Yanıt kaybında durum uzlaştırılır; POST tekrarı otomatik değildir. 7 yeni QR testiyle 28 Flutter testi geçti, analiz temiz. Ayrıntılar ve hasar denemesi sırası [QR kontrolünde](qr-manual-audit.md). Backend/görüntü kodu değişmedi; onların önceki test sayıları yeniden doğrulama değildir.

### 4 Aralık 2026: QR sonrasında yanlış bağlantı uyarısının kök nedeni

Yeni regresyon testleri `setState` içinde `Future` döndüren iki liste atamasını yakaladı: eşya sahibi `_requests`, kiracı `_items`. Debug APK'daki Flutter hatası, QR doğrulaması başarılı olsa bile genel bağlantı uyarısına dönüşebiliyordu. Senkron blok atamalarıyla düzeltildi. Eşya sahibi ekranında kalıcı onay, durum/listeden uzlaştırma, eski teslim satırından yanlış iade taramasını önleme ve belirsiz QR sonucuna GET kontrolü eklendi. 38 Flutter testi geçti; analiz temiz. [QR kontrol belgesi](qr-manual-audit.md) ayrıntıları içerir.

Kullanıcının yeni fiziksel denemesinde kitap kapağının sağ üst köşesi bilerek katlandı. API üzerinden aynı kayıtlı fotoğraflarla yapılan tam görüntü ve seçili alan karşılaştırmaları bu köşeyi kırmızıyla işaretledi; kullanıcı da değişikliğin o bölgede olduğunu doğruladı. Önceki karedeki kablonun sonraki karede bulunmaması ek aday üretti. Bu tek pozitif çift genel hasar doğruluğu değildir. Fotoğraflar ve `physical-change-dec04` raporları yerelde kaldı; görüntü algoritması bu QR düzeltmesinde değiştirilmedi.

## English

This document includes current behavior, remaining integration work and dated development/test records. Earlier test counts describe their historical snapshots. Most recently recorded verifications: **18 backend**, **38 Flutter**, **46 Python** tests. Flutter tests were rerun for the latest QR fix; backend and Python counts are from earlier verifications.

### Implemented development workflow

Flutter creates/lists/cancels reservations and exposes an owner demo inbox.
Approved reservations can issue a five-minute one-use delivery QR, upload delivery
photos, and transition to Active when verified. Active rentals can upload return
photos, report damage, compare images and complete through a return QR.
Lifecycle records and photos/reports are persisted through EF Core/PostgreSQL.

All `/api/demo/*` routes return 404 outside Development. They use the fixed demo
item and renter and DO NOT provide authentication or real owner verification.
Do not expose this development API to the public Internet.

### Local services

- API: `http://localhost:5125`
- Android emulator host alias: `http://10.0.2.2:5125`
- PostgreSQL host port: `55432` (container `5432`)
- Comparison service: `http://localhost:8001`
- `docker compose up -d --build` starts the comparison service and PostgreSQL.
- Supply `SHARESPACE_DB_PASSWORD` through the shell; never commit passwords.
- Start the API with `ConnectionStrings__ShareSpace` supplied in its environment.
- API startup applies EF migrations. Existing data is preserved by additive migrations.
- The PostgreSQL overlap guard requires `btree_gist` extension privileges. If old
  data already overlaps, resolve those records before applying the constraint.
  The migration deliberately fails rather than deleting conflicting data.

Images live outside the web root under API `uploads/`, with generated names.
The demo accepts JPEG/PNG files up to 10 MB. Before storage, the Python validation
endpoint decodes the image and checks dimensions (minimum side 64 pixels,
maximum 30 million pixels). Uploads require the image service to be available.
Production integration needs authenticated file access, retention and storage backups.

### Integration work requiring the other branches

Replace demo identities with verified JWT claims. Resolve owners from the listing
module, not a client-supplied owner ID. Restrict reads and status actions to the
appropriate party. Agree the user/item ID types, owner permissions, database
context and migration ownership with the team. Existing reservation endpoints
still need this authorization before production.

FCM/SignalR are the fourth member's integration: publish reservation decisions and
delivery/return events through their agreed notification contracts.

### Image comparison limitations

ORB + RANSAC aligns textured images; SSIM detects visible differences within shared
coverage. Weak texture, viewpoint, lighting, moved backgrounds or occlusion can
produce inconclusive or false-positive results. Red boxes support human review;
the service never decides liability or deducts deposits. Use controlled photo
angles and a labeled evaluation set before reporting accuracy.

### Manual test pack (partially completed)

1. Create, reject/approve, cancel and rebook through mobile.
2. Capture the delivery photo while Approved. In Kiralamalarım, show the QR
   on one screen. In Gelen talepler, open the scanner for that reservation on
   the other device and scan it once.
3. Confirm Active, DeliveryRecord and RentalTransaction; reject QR replay.
4. Capture return photo, add damage report and compare paired images.
5. Repeat the two-screen workflow for the return QR and confirm Completed
   and ReturnRecord.
6. Test expired/invalid QR, rejected camera permission, offline API, missing
   comparison service, invalid upload and oversized image.
7. Repeat on a real Android phone; iOS build requires macOS/Xcode.

QR camera testing needs a second screen showing the issued QR. Development
identity handling is a single-demo-party prototype, not two-party authorization.

### Initial verification snapshot (2026-11-28)

- Backend: 13 tests, including persisted delivery/return and QR replay checks.
- Flutter: 3 tests (reservation form state and HTTP request/conflict behavior).
- Image comparison: 5 tests (identical, changed, textureless, corrupt and valid uploads).
- Dart analysis: no issues.
- Android debug APK built successfully on 2026-11-28 using the Windows Flutter
  and Android SDK toolchain. Output: `mobile/build/app/outputs/flutter-apk/app-debug.apk`.
  Physical Android camera capture, photo upload, delivery QR and return QR were
  manually exercised on OPPO Reno5 Lite (Android 13) on 2026-11-28.
- iOS: platform files and camera/photo usage descriptions included; build not
  executed on Windows and requires macOS/Xcode.
- All four PostgreSQL migrations and the overlap exclusion constraint were verified
  in the local container on 2026-11-28.
- A live API/PostgreSQL/FastAPI check completed reservation creation, approval,
  delivery photo, single-use delivery QR, return photo, damage report, image
  comparison and return QR. Persisted status was Completed with delivery/return
  records and a closed rental transaction. Invalid JPEG data was rejected.
- Two concurrent requests for the same item and dates returned 201 and 409.
- Physical-phone checks also confirmed Completed status, retained delivery/return
  photos, and persisted damage-report descriptions after completion.
- A live mismatched-reservation QR request was rejected with HTTP 404 without
  modifying rental state. Automated tests cover replay, expiry, wrong user,
  purpose and token. Backend 13, Flutter 3 and Python 5 tests passed again.
- QR verification now reconciles rental status after a failed response, avoiding
  a misleading failure when the server has already completed the transition.
  Invalid QR payloads still fail before submission. The earlier phone error's
  exact cause was not established; Completed status was verified separately.
- USB testing requires `adb reverse tcp:5125 tcp:5125` after a disconnected or
  restarted debugging session. QR connection failures now identify connectivity.
- Actual scene comparison displayed background/hand differences on an undamaged
  mouse. The new selected-region workflow below reduces outside-background
  influence; accuracy evaluation on labeled real scenes remains outstanding.

### Selected-region image comparison (2026-11-28)

- Flutter now asks the user to draw an object rectangle in each photo before
  comparison. The displayed image excludes letterboxing from normalized coordinates;
  reverse drags and out-of-bounds drags are supported. Select the same complete
  object face in both images, with as little hand/background as possible.
- `POST /api/demo/evidence/{reservationId}/compare` accepts an optional JSON body:
  `beforePhotoId`, `afterPhotoId`, `before` and `after`. Each region contains
  normalized `x`, `y`, `width`, `height` in [0,1]. A missing body retains legacy
  whole-image comparison. Flutter always sends selected regions and both IDs.
- The API checks bounds and both latest photo IDs; stale selections return 409.
  Regions are forwarded as `before_region` / `after_region` multipart JSON fields.
  Python checks a minimum 64-pixel side after resizing the whole image to max 1200.
  Original photos are never modified; no database migration is needed.
- ORB/RANSAC now operates on cropped regions. Inlier spatial coverage, projected
  quadrilateral geometry and overlap are checked. Small global exposure shifts are
  compensated; large lighting or scene changes yield `inconclusive`, requiring
  manual review. Large damage can also produce this result; it is not cleared.
- `boxes`, `imageWidth` and `imageHeight` refer to the cropped delivery coordinate
  frame. `annotatedImageBase64` is the aligned cropped return photo.
  `comparisonScope=selected_regions` identifies successful scoped results.
- This is user-assisted region selection, not automatic object segmentation.
  Background or hands left inside a selected rectangle can still cause false
  positives. No similarity value is a calibrated probability of damage.
- Regression checks: 18 backend, 5 Flutter and 13 Python tests passed. New checks
  cover changed backgrounds with unchanged objects, preserved object changes,
  independent crop positions, exposure shifts, large changes, invalid/tiny regions,
  coordinate mapping and stale photo IDs. Dart analysis is clean.
- Live API/PostgreSQL/Python checks verified selected comparisons and 400/409
  rejection paths; actual multipart parsing excluded a synthetic changed background.
  An existing mouse photo pair with a trial crop returned `localized_matches`
  rather than unreliable boxes. Phone verification of the new selector is pending.
- Alignment reference: [OpenCV feature matching and homography](https://docs.opencv.org/4.x/d7/dff/tutorial_feature_homography.html).

### Mobile usability update (2026-11-28)

- Shared navy/lavender theme with a gradient home card, consistent cards, distinct
  success/waiting/error status colors, and human-readable
  Turkish dates replace raw status names and ISO timestamps. Official Flutter
  localizations also translate the date picker and system dialogs into Turkish.
- Home separates renter actions (Kiralamalarım ve fotoğraflarım) and the owner
  demo inbox (Gelen talepler ve QR okutma). The current listing remains an explicit
  demo item; real listing metadata still requires integration with the listing module.
- Rental cards open the photo/workflow page directly, with an optional active-only
  filter. Reservation details and cancellation remain separate actions.
- The workflow page shows latest delivery/return thumbnails, lifecycle progress,
  comparison results and a separate QR step. Notes/history live in expandable
  sections. Delivery comparison is hidden until return is relevant; renter QR
  display requires a photo for that stage in the UI. Existing backend rules are
  unchanged: this UI requirement is not a server-side evidence policy.
- QR pages explicitly distinguish renter code display from owner camera scanning.
  Owner scanning refreshes the reservation first and shows a result message.
  Completed rentals have no QR action. This remains a development role simulation,
  not implemented JWT owner authorization.
- Region selection now shades the excluded area, offers reset and uses plain
  language instead of pixel-size instructions. Comparison results scroll into view.
  Canceling photo selection no longer displays an incorrect upload success message.
- Seven Flutter tests passed, including narrow-screen/large-text completed-rental
  notes and disabled delivery QR before a photo exists. Dart analysis is clean.
  The UI APK was built and installed on the physical Android phone. New comparison
  accuracy was not claimed from the user's screenshot, which showed a QR page.

### Widespread-difference quality guard (2026-11-28)

- A subsequent real comparison screenshot showed boxes around the mouse outline,
  wheel and reflective surface despite full-object selection. Region selection
  alone cannot make a single homography valid for a curved reflective object.
- Before annotation, a bounding rectangle covering over 60% of the crop, or
  changes occupying over 10% of valid pixels in at least six cells of a 3x3 grid,
  now yields `inconclusive` / `distributed_differences`. No red-box image is
  returned. This is a conservative heuristic, not a calibrated damage classifier.
- Large or multiple genuine defects can also trigger this guard. The UI explicitly
  asks for manual inspection and never treats an inconclusive result as no damage.
- Fifteen Python tests pass, including thin outline changes and widespread changes
  becoming inconclusive while localized changes remain marked.
- Local evaluation of the existing mouse pair used 16 full-object crop variants:
  11 prior boxed outputs became inconclusive; four were already inconclusive for
  localized matches and one for large scene change. These crops approximate full
  object selection; the exact phone selection was not logged. This is a regression
  observation on one pair, not an accuracy estimate or a labeled evaluation set.
- Real user photos were kept outside the repository and were not committed.

### Illumination-resistant structure comparison (2026-11-28)

- `photometry.py` removes smooth log-intensity shading at two relative spatial
  scales, with normalized convolution restricted to common valid pixels. A robust
  single global contrast scale reduces gamma differences; fitting a per-pixel warp
  or per-pixel intensity mapping is deliberately avoided to preserve local marks.
- CLAHE stabilizes feature matching. Candidate regions require both normalized
  structural dissimilarity and local-detail contrast. Connected pixel components
  replace contour-area/opening filtering so thin scratches are retained.
- Extreme changes in clipped dark/bright pixels yield `lost_surface_detail`:
  normalization cannot reconstruct missing image information. Existing spatial,
  overlap, geometry and widespread-difference review gates remain enabled.
- Successful results include `comparisonMethod=multiscale_log_structure_v1`.
  `similarity` now measures normalized structure, while `rawSimilarity` reports
  uncorrected grayscale SSIM. Neither is a damage probability; clients must not
  compare similarity scores across method versions as if they were equivalent.
- Twenty Python tests pass. Controlled regressions cover exposure, smooth shading,
  a soft hotspot, gamma, 2/3-pixel dark lines, 25-pixel dark patches and clipping.
  Those synthetic defects do not establish performance on physical scratches.
- A before/after benchmark on a generated texture and a cropped real mouse photo,
  each with four synthetic lighting transforms, improved box-free comparison of
  unchanged surfaces from 5/8 to 8/8 and synthetic scratch localization from 6/8 to
  8/8. These are local regression counts, not population accuracy. Real photos stay
  outside the repository. Broader labeled evaluation is still required.
- The original pair of independently captured mouse images still returns
  `distributed_differences` for the trial crop: illumination handling improved, but
  viewpoint/curved-surface registration is not solved. Strong reflections, sharp
  cast shadows, smooth stains and color-only damage remain important limitations.
  A box-free result means no detected structural candidate, never damage-free.
- Docker packaging includes the new module. No database/API credential changes
  or external AI service are introduced.
- Method background: [MIT Computational Photography: illumination effects](https://people.csail.mit.edu/fredo/comp-photo-book/08-single-image-computational-photography-09-illumination-related-effects-in-a-single-image.html).

### QR error-message follow-up (2026-11-28)

- A reported verification failure was followed by a read-only check showing the
  latest demo reservation Active and its delivery token consumed at 22:34 local.
  Delivery therefore persisted; the exact cause of the reported UI message was
  not established. No rental status was manually changed during diagnosis.
- QR API calls now distinguish missing-record (404), invalid-input (400) and
  used/expired/state-conflict (409) responses with actionable Turkish messages.
  `ReservationApiException.statusCode` retains the response code without exposing
  QR contents. The existing status reconciliation after verification is retained.
- Nine Flutter tests pass, including HTTP 404/409 QR message checks; analysis clean.

### Low-texture registration follow-up (2026-11-28)

- The latest fixed-background mouse pair is a different pair from the earlier
  hand-held images. It was inspected separately. Both new photos compare with
  themselves without boxes. Approximate full-object crops of the independent
  pair still have surface differences, despite a strong whole-area appearance match.
- `alignment.py` retains ORB/RANSAC and adds selected-region-only affine ECC when
  feature evidence is insufficient or localized. ECC must converge above 0.97
  correlation, pass intensity-variation, bounded scale/shear/translation and overlap
  checks. The surface comparison also requires mean normalized SSIM >= 0.96 for
  fallback registration; otherwise it returns `surface_alignment_uncertain`.
  These are conservative engineering gates, not calibrated accuracy/confidence.
- No local deformation is fitted. New-mark tests verify that the global affine
  registration does not erase the tested localized defect.
- When whole-area ECC supports appearance similarity but surface comparison is
  still inconclusive, `overallAppearance=similar` distinguishes general appearance
  from surface-condition certainty. This is not an identity or damage-free verdict.
- Flutter explains that localized feature evidence does not mean a small selection.
  Inconclusive results lead to the existing photo previews rather than repeated
  instructions to resize the crop. A similar-appearance result has its own heading.
- Twenty-five Python tests pass, including identical low-texture shapes, translation
  plus exposure, preservation of a new mark, rejection of uniform/unrelated images,
  and the previous lighting checks. Docker includes `alignment.py`.
- The real photo checks used approximate full-object crops, not logged exact phone
  coordinates. Surface-condition evaluation on independent captures is still limited.
- Algorithm reference: [OpenCV ECC registration](https://legacy-docs.opencv.org/4.x/dc/d6b/group__video__track.html).

### Repeatable evaluation (2026-12-01)

Use `services/image-comparison/evaluation.example.json` as the manifest format.
Store real photos and the working manifest outside the repository. Photo paths
are resolved relative to that manifest. Labels are user-supplied `unchanged`,
`changed` or `unlabeled`; `beforeRegion` and `afterRegion` are optional normalized
regions using the same contract as the service.

From the image-comparison service directory, run:

```text
python evaluate.py --manifest C:/path/to/dataset.json --output C:/path/to/report.json
```

The report separates compared cases, inconclusive cases, input errors, unchanged
pairs with/without candidates and changed pairs with/without candidates. An
inconclusive pair is never counted as an unchanged success. Candidate presence is
only a pair-level observation: it does not establish correct defect localization
or real-world damage accuracy. Missing files fail with a nonzero exit code and
are not treated as clean comparisons. Reports exclude image data and file paths.

All 28 Python tests pass, including evaluation-count integrity checks. A local
three-case report for the saved mouse photos contains two self-comparisons without
candidates and one independent capture pair that remains inconclusive. Its
`unchanged` label reflects the user's report, not an independently measured truth.
Experiments with foreground separation and tolerant edges were kept outside the
application: neither reliably solved the independent-pair case. The deployed
comparison algorithm was not changed by those experiments.

### December 1, 2026: guided capture

- The return camera overlays the latest delivery photo with adjustable opacity. Orientation and center-crop ratio follow the reference, which is never blended into the saved photo. Review/retake precede explicit upload; gallery remains available.
- `guided_capture_page.dart` owns camera lifecycle, permission/error handling and preview; `guided_photo.dart` handles EXIF orientation, center cropping and JPEG preparation. No backend contract/database change.
- Analysis clean; 15 Flutter tests passed. Android APK built and installed on the OPPO. A real capture check with the user is next; iOS was not tested.
- Lighting/angle false differences on the old photo pair remain unresolved. Local optical-flow, patch and perceptual-feature experiments did not reliably separate them from damage; experimental code/model were not shipped. Guided capture does not guarantee damage classification.

### December 1, 2026: fixed photo regression dataset

The local dataset contains 24 synthetic controls plus four crop/full-frame scenarios from two real photo pairs. All 12 unchanged controls were box-free; all 12 artificial-line controls produced candidates. Three real-capture scenarios were inconclusive; the old unchanged pair's full-frame result produced 14 false candidate boxes. The new pair is unlabeled. These are not general accuracy estimates. 32 Python tests passed; the alignment algorithm is unchanged. Commands and limitations are in the [service guide](../services/image-comparison/README.md). Private photos were not added to Git.

### December 1, 2026: bidirectional support and SIFT

Both input match distributions are validated and at least 12 RANSAC inliers are required. Reciprocal-match SIFT is attempted when ORB is insufficient. All 37 Python tests passed, including controlled 0.35 scale/40° rotation and artificial-mark preservation. The 24 local synthetic controls retained their results. The old full-frame pair's 14 false boxes now become inconclusive; all four real-pair scenarios remain inconclusive. This does not solve the mouse comparison. Private photos/reports remain outside Git. No API contract or mobile change.

### December 1, 2026: side-by-side human review

`photo_review_page.dart` displays the latest delivery/return pair with timestamps. Features include independent zoom/pan (1–8×), side-by-side/stacked layouts, reset and image-load retry. “Yan yana incele” and the inconclusive result's “Fotoğrafları incele” in `rental_evidence_page.dart` open this screen. This supports human inspection; it does not solve alignment or establish damage. Stored photos, rental status and API contracts are unchanged. Analysis clean; 17 Flutter tests passed. A user check of pinch gestures on the phone is next.

### December 1, 2026: visible zoom controls

Following feedback that a single tap did not zoom, each review photo now has + / − buttons, a zoom indicator and double-tap zoom/reset. Centered detail is preserved within 1–8×; images remain independent. All 18 Flutter tests passed, including latest-pair navigation, button zoom, double-tap, zoom-out and reset; analysis clean.

### December 1, 2026: offline LightGlue / LoFTR experiment

`benchmark_learned.py` enables repeatable runs with version/hash-pinned local weights. LightGlue retained 24 synthetic controls, with all four real scenarios inconclusive. LoFTR produced one false-candidate result (15 boxes) and three inconclusive results on the four real scenarios. Neither was promoted to the production path; mobile is unchanged. The user confirmed only unchanged examples are available; real damage detection cannot be validated. All 40 Python tests passed. Models, private photos and raw reports remain outside Git. Setup/usage is in the [service guide](../services/image-comparison/README.md).

### December 4, 2026: book-cover evaluation

The user's new book photo pair was added to local regression data. Selected/full-frame false candidates were 4/9 for the current pipeline, 9/7 for LightGlue and 2/11 for LoFTR. The current pipeline retained 24 additional synthetic controls; no method produced a box-free result on the real pair. No algorithm/mobile change; code tests were not rerun. Photos stayed local. See the [book evaluation](book-comparison-evaluation.md).

### December 4, 2026: energy-constrained structural coherence

`photometry.coherent_candidates` checks local phase and energy together. `app.py` retains whole-scene uncertainty decisions on the initial difference mask, and draws insufficiently observed borders orange via `uncertainBoxes`. `comparison_feedback.dart` does not call these clean results; evaluation counts `uncertainOnly`. No new dependency, migration or learned model is required.

The fixed selected book region changed from 4 red candidates to 0 red + 1 orange; full-frame results changed from 9 to 1 red + 2 orange. All 48 synthetic controls were retained, and target points for six artificial dark/light lines across separate book captures were marked. One marked example retains an extra false candidate. Mouse comparisons remain inconclusive; real damage performance is unverified. All 46 Python / 21 Flutter tests and a local HTTP check passed. Services updated; APK built. Coverage definitions and limitations are in the [service guide](../services/image-comparison/README.md).

### December 4, 2026: QR workflow audit

The latest demo record contains one delivery verification, one return verification, two photos and a completed rental. The first two delivery codes were unused; the third was consumed. The historical connection warning's exact cause could not be established. Added missing renter QR status tracking: active-screen GET polling every three seconds, manual checks, specific error categories and confirmation on navigation back. Lost verification responses are reconciled without automatic POST retries. All 28 Flutter tests passed, including seven new QR cases; analysis clean. See the [QR audit](qr-manual-audit.md) for evidence and change-test order. Backend/image code was unchanged; earlier test counts do not represent new reruns.

### December 4, 2026: root cause of the false connection warning after QR

Regression tests caught two Future-returning `setState` assignments: owner `_requests` and renter `_items`. Flutter's debug-APK error could become a generic connection warning even after successful QR verification. Synchronous block assignments fix both. Added persistent owner confirmation, state/list reconciliation, prevention of stale delivery rows opening a return scanner, and GET checks for unknown QR outcomes. All 38 Flutter tests passed; analysis clean. See the [QR audit](qr-manual-audit.md).

In the user's new physical trial, the upper-right book-cover corner was deliberately folded. Full-frame and selected-region API comparisons of the stored photos marked that corner red; the user confirmed the location. A cable present only in the earlier photo produced an additional candidate. One positive pair does not establish general damage accuracy. Photos and `physical-change-dec04` reports remain local; the image algorithm was unchanged by this QR fix.
