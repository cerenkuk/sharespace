# Görsel karşılaştırma test seti / Image comparison test set

## Türkçe

`build_evaluation_set.py`, iki yerel fotoğraftan tekrarlanabilir bir regresyon kümesi üretir. Kişisel fotoğrafları depo dışında tut. Servis klasöründen çalıştır:

```powershell
python build_evaluation_set.py --delivery C:/photos/delivery.jpg --return-photo C:/photos/return.jpg --output C:/local-tests/new-dataset
python evaluate.py --manifest C:/local-tests/new-dataset/cases.json --output C:/local-tests/new-dataset/baseline.json
python -m unittest discover -v
```

Çıktı klasörü yeni olmalıdır; mevcut bir kümeyi üzerine yazarak değiştirmez. Görseller servisin kendi çözme, yön ve boyut kurallarıyla okunur, PNG olarak saklanır. Her kaynak için 12 kontrol, ayrıca bir bağımsız çekim çifti üretilir:

- Altı değişikliksiz kontrol: aynı görüntü, düşük pozlama, gamma, yumuşak gölge, hafif bulanıklık ve küçük öteleme.
- Altı pozitif kontrol: üç konum/kalınlıkta yapay koyu çizgi; normal ve gölgeli ışıkla. Bunlar gerçek hasar örnekleri değildir.
- İki farklı çekim `independent_captures` grubunda tutulur. Varsayılan etiketi `unlabeled` olur. Yalnızca insan tarafından doğrulandıysa `--pair-label unchanged` veya `changed` kullan.

İsteğe bağlı `--before-region` ve `--after-region`, `evaluation.example.json` ile aynı normalize JSON koordinatlarını kabul eder; ikisini birlikte ver. Çizgiler bu alanın içinde üretilir. Gerçek uygulamadaki seçimin aynısını kullanmak için koordinatları kaydet; farklı kırpmalar farklı deneylerdir.

`evaluate.py`, `groups` altında yapay kontrolleri ve bağımsız çekimleri ayrı sayar. `inconclusive` ve dosya hataları başarı sayılmaz. Kutusuz sonuç hasarsızlık kanıtı değildir; pozitif bir kontrolde kutu çıkması da doğru konumu bulduğunu tek başına kanıtlamaz. Bu araç aday varlığını ölçer; gerçek hasar doğruluğu, yerelleştirme başarısı veya bağımsız örnek sayısı üretmez.

1 Aralık 2026 başlangıç ölçümü: 24 yapay kontrolde 12 değişikliksiz örnek kutusuz, 12 yapay çizgili örnek kutulu sonuçlandı. Üç fotoğraftan oluşturulan dört bağımsız çekim senaryosunun üçü belirsiz kaldı; kullanıcının değişikliksiz dediği eski çiftin tüm görüntü karşılaştırmasında 14 yanlış aday kutu çıktı. Bunlar yalnızca iki gerçek fotoğraf çiftidir; dört bağımsız eşya değildir. Yeni çekim çiftinin etiketi doğrulanmadığı için boş bırakıldı. Fotoğraflar ve tam rapor yerelde, depo dışında saklandı. Son doğrulama: 32 Python testi geçti. Algoritma değiştirilmedi.

Sonraki algoritma değişikliği aynı sabit manifest üzerinde karşılaştırılmalı: yeni gerçek çiftte belirsizlik azalmadan ve yanlış adaylar düzelmeden sorun çözülmüş sayılmaz; yapay çizgi kontrolleri de kaybolmamalıdır. Ayrı eşya ve gerçek hasar örnekleri olmadan genel başarı yüzdesi çıkarılamaz.

### Hizalama güncellemesi — 1 Aralık 2026

ORB'nin eşleşmeleri artık her iki fotoğrafta da en az %5 alanı desteklemeli ve en az 12 RANSAC iç noktası içermelidir. ORB başarısız olursa karşılıklı oran testi kullanan SIFT denenir; sonrasında önceki seçili-alan ECC yolu korunur. Tüm yöntemler tek genel dönüşüm kullanır, yerel yüzey deformasyonu uygulamaz.

Kontrollü düzlem testinde 0,35 ölçek ve 40° dönüş SIFT ile karşılaştırılabildi; çizgisiz örnekte kutu çıkmadı, yapay çizgi doğru konumu kapsayan kutuda kaldı. Bu kontrol gerçek eğimli mouse yüzeyinin çözüldüğü anlamına gelmez. Sabit 24 yapay kontrolün sonucu korunurken eski çiftin tüm-alan karşılaştırmasındaki 14 yanlış kutu belirsiz sonuca dönüştü. Gerçek çekim senaryolarının **dördü de belirsiz**; başarılı karşılaştırma sayısı artmadı. 37 Python testi geçti. Yerel ayrıntılı rapor `alignment-v2.json` olarak başlangıç raporunun yanında tutulur.

## English

`build_evaluation_set.py` creates repeatable local regression controls from two photos. Keep private photos outside the repository. Run from this service directory:

```powershell
python build_evaluation_set.py --delivery C:/photos/delivery.jpg --return-photo C:/photos/return.jpg --output C:/local-tests/new-dataset
python evaluate.py --manifest C:/local-tests/new-dataset/cases.json --output C:/local-tests/new-dataset/baseline.json
python -m unittest discover -v
```

The output directory must be new; existing datasets are never overwritten. Images use the service's decoding, orientation and size contract and are stored as PNGs. Each source produces 12 controls, plus one independent capture pair:

- Six unchanged controls: identity, lower exposure, gamma, smooth shading, mild blur and small translation.
- Six positive controls: artificial dark lines at three positions/widths, under normal and shaded lighting. These are not real damage examples.
- Separate captures belong to `independent_captures`, defaulting to `unlabeled`. Supply `--pair-label unchanged` or `changed` only after human verification.

Optional `--before-region` and `--after-region` accept normalized JSON coordinates matching `evaluation.example.json`; provide both. Lines are generated inside that region. Preserve the application's selected coordinates for reproducibility; different crops are different experiments.

`evaluate.py` reports synthetic and independent captures separately under `groups`. Inconclusive outcomes and file errors are not successes. No boxes does not prove an undamaged object; a box on a positive control alone does not prove correct localization. This tool measures candidate presence, not real damage accuracy, localization quality or independent sample counts.

December 1, 2026 baseline: all 12 unchanged synthetic controls produced no boxes; all 12 artificial-line controls produced boxes. Of four independent-capture scenarios from three photos, three were inconclusive. The full-frame comparison of the old pair reported unchanged by the user produced 14 false candidate boxes. These represent only two real photo pairs, not four independent objects. The new capture pair remains unlabeled pending verification. Photos and the full report are stored locally outside the repository. Validation: 32 Python tests passed. The comparison algorithm was not changed.

Evaluate subsequent algorithm changes against this fixed manifest: the issue remains unresolved until real-pair abstentions and false candidates improve while artificial-line controls remain detectable. General accuracy requires separate objects and real damage examples.

### Alignment update — December 1, 2026

ORB matches must now support at least 5% of each input and contain at least 12 RANSAC inliers. When ORB fails, reciprocal-ratio SIFT is attempted, followed by the existing selected-region ECC path. All methods use one global transform, without local surface deformation.

A controlled planar image at 0.35 scale and 40° rotation was compared with SIFT: the unmarked control had no boxes, while an artificial mark retained a box covering its location. This does not solve the real curved mouse surface. Results on all 24 fixed synthetic controls were preserved; the old full-frame pair's 14 false boxes became an inconclusive result. **All four real-capture scenarios remain inconclusive**; successful comparisons did not increase. 37 Python tests passed. The detailed local `alignment-v2.json` report is retained alongside the baseline.
