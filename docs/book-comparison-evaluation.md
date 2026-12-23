# Kitap kapağı karşılaştırması / Book-cover comparison

## Türkçe

4 Aralık 2026'da kullanıcı aynı kitabın iki hasarsız fotoğrafını sağladı. Önceden var olan katlanma/yıpranma izleri başlangıç durumudur; yeni hasar etiketi değildir. Görseller ve ham raporlar yerelde, depo dışında tutulur.

Fotoğraflar servisle aynı çözme/yön/boyut sözleşmesiyle okundu. İki senaryo sabitlendi: tüm görüntü ve kapağın iç bölümünden seçili alanlar. Seçili alan koordinatları sırasıyla `{x:0.12,y:0.13,width:0.70,height:0.77}` ve `{x:0.08,y:0.12,width:0.72,height:0.77}`. Bunlar kullanıcının telefonda seçtiği alanlar değil, yerel değerlendirme için kaydedilmiş seçimlerdir.

| Yöntem | Seçili alandaki aday kutu | Tüm görüntüdeki aday kutu |
| --- | ---: | ---: |
| Mevcut ORB/SIFT/ECC yolu (ORB kabul edildi) | 4 | 9 |
| SuperPoint + LightGlue | 9 | 7 |
| LoFTR outdoor | 2 | 11 |

Bu değişikliksiz çiftte tüm kutular yanlış adaydır. Üç yöntem de geometrik hizalama kurdu ve `review_required` döndürdü; hiçbirinin kutu üretmesi gerçek hasar tespiti değildir. Seçili alanın veya tüm görüntünün daha iyi sonucunu seçip yöntemi başarılı saymak doğru olmaz. Bu iki senaryo tek fiziksel fotoğraf çiftidir; bağımsız iki doğrulama örneği değildir.

Mevcut yöntemin seçili alandaki SSIM temelli yüzey benzerliği yaklaşık 0,917; kapsaması yaklaşık 0,992 oldu. Bunlar hasarsızlık olasılığı veya doğruluk yüzdesi değildir. Yüksek kapsama rağmen yanlış adaylar devam ettiği için sorun yalnızca mouse yüzeyinin eğriliğine bağlanamaz.

Ek olarak iki kitap fotoğrafından üretilen 24 yapay kontrol mevcut yolda çalıştırıldı: 12 değişikliksiz kontrol kutusuz, 12 yapay çizgili kontrol aday kutulu sonuçlandı. Bunlar gerçek bağımsız hasar örnekleri değildir; bu başarı gerçek çekimlerdeki yanlış adayları ortadan kaldırmaz.

Yerel `book-regression-dec04` klasöründe `cases.json`, `real-cases.json`, `baseline.json`, `lightglue.json`, `loftr.json`, `selected-result.json`, `full-result.json` ve kutulu önizlemeler bulunur. `baseline.json` 24 yapay kontrol + iki gerçek çekim senaryosunu; öğrenilmiş yöntem raporları yalnızca iki gerçek senaryoyu içerir. Tekrar çalıştırma araçları [servis belgesinde](../services/image-comparison/README.md) açıklanır. Bu çalışma üretim algoritmasını değiştirmedi; kod testleri yeniden çalıştırılmadı.

Sonuç: düz ve ayrıntılı bir kapakta hizalama kurulabilse de yüzey karşılaştırması yeterince güvenilir değildir. Değişikliksiz gerçek çiftlerde yanlış adayları azaltırken yeni işaretleri koruyan bir karşılaştırma yaklaşımı doğrulanmadan yöntem telefona alınmamalıdır.

## English

On December 4, 2026, the user supplied two unchanged photos of the same book. Existing creases/wear belong to the baseline, rather than a new-damage label. Photos and raw reports remain local, outside Git.

The service's decoding/orientation/size contract was reused. Two scenarios were fixed: full images and selected inner-cover regions. Regions are `{x:0.12,y:0.13,width:0.70,height:0.77}` and `{x:0.08,y:0.12,width:0.72,height:0.77}` respectively. These are recorded local evaluation crops, not selections made by the user on the phone.

| Method | Selected-region candidate boxes | Full-frame candidate boxes |
| --- | ---: | ---: |
| Current ORB/SIFT/ECC pipeline (ORB accepted) | 4 | 9 |
| SuperPoint + LightGlue | 9 | 7 |
| LoFTR outdoor | 2 | 11 |

All boxes on this unchanged pair are false candidates. Each method accepted a geometric alignment and returned `review_required`; candidates are not verified damage. Choosing whichever crop/full-frame result looks better would overstate success. Both scenarios come from one physical photo pair, not two independent validation examples.

The current selected-region surface similarity was approximately 0.917 with coverage approximately 0.992. These are not probabilities of an undamaged object or accuracy percentages. False candidates despite high coverage mean the problem cannot be attributed solely to the curved mouse surface.

The current pipeline also evaluated 24 synthetic book controls: 12 unchanged controls produced no boxes, and 12 artificial-line controls produced candidates. These are not independent real-damage examples; success on them does not remove false candidates on separate captures.

The local `book-regression-dec04` directory contains `cases.json`, `real-cases.json`, `baseline.json`, `lightglue.json`, `loftr.json`, `selected-result.json`, `full-result.json` and annotated previews. The baseline includes 24 synthetic controls plus two real-capture scenarios; learned-model reports include only the two real scenarios. Reproduction tools are described in the [service guide](../services/image-comparison/README.md). The production algorithm was unchanged and code tests were not rerun for this evaluation.

Conclusion: geometric alignment on a flat, detailed cover still does not provide reliable surface comparison. Deployment requires validation that false candidates on unchanged real captures decrease while new marks remain detectable.
