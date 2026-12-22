# Yaklaşık konumla harita ve liste

Ana sayfadaki **Yakınımdaki ilanlar** kartı Keşfet ekranının harita görünümünü açar. Keşfet içindeki **Liste / Harita** seçimi aynı sonuçları gösterir; kategori, şehir, fiyat ve müsaitlik filtreleri korunur.

**Yakınımdaki ilanlar** düğmesi kullanıcı açıklamayı kabul ettikten sonra işletim sisteminden konum izni ister. Uygulama yalnızca kullanım anında yaklaşık konum alır; Android'de yalnız `ACCESS_COARSE_LOCATION` izni vardır. Konum reddedilirse veya servis kapalıysa liste ve şehir filtresi çalışmaya devam eder. Arka plan takibi yoktur.

Koordinatlar mobilde istekten önce ve backend'de 0,02 derecelik sabit hücre merkezine dönüştürülür. Mesafeler de bu yaklaşık bölgelerden hesaplanır. Eski kayıtların hassas koordinatları API yanıtlarında dönmez. Bu gizlilik garantisi ilan açıklamasına kullanıcının kendisinin yazacağı adresleri veya fotoğraf içeriklerini kapsamaz.

İlan ekleme/düzenleme ekranında isteğe bağlı **Bölge seç** bulunur. Noktası olmayan eski ilanlar listede kalır; haritada uydurma konum gösterilmez. Aynı bölgedeki ilanlar sayılı bir işarette gruplanır; işarete basınca ilan kartları açılır.

Harita OpenStreetMap katmanlarını kullanır. Harita sağlayıcısı görüntülenen harita bölgelerine ilişkin ağ isteklerini alır. Görünür atıf, uygulamaya özgü User-Agent ve flutter_map'in disk önbelleği korunur. Toplu indirme/çevrimdışı harita özelliği yoktur. Sağlayıcı adresi `MAP_TILE_URL` derleme ayarıyla değiştirilebilir. Harita hizmeti erişilemezse liste kullanılabilir.

## İstenen örnekler

`demo/requested-map-listings.json` altı kategorinin tamamını içerir. Ceren: Erzurum kamp çadırı ve Ankara bilgisayar. Sevgi: İstanbul fotoğraf makinesi, İzmir bisiklet ve Bursa matkap. Demo: Antalya sandalye. Fotoğrafların kaynak/lisansları `demo/photo-credits.json` içindedir.

`python scripts/prepare_requested_map_demos.py --validate-only` manifesti ve görselleri kontrol eder. Canlıya eklemeden önce mevcut kullanıcı kimlikleri doğrulanır ve veritabanı yedeği alınır. Hazırlama aracı yalnız açıkça verilen üç kullanıcı kimliğiyle idempotent SQL ve özel bucket için altı görsel hazırlar; kendisi veritabanına bağlanmaz veya hesap değiştirmez. Bu dosyanın depoda bulunması ilanların canlıya eklendiği anlamına gelmez.
