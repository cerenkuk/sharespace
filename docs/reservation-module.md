# Rezervasyon, QR ve görüntü işleme / Reservation, QR and image processing

[Türkçe](#türkçe) | [English](#english)

## Türkçe

### Kapsam

1. Rezervasyon talebi ve tarih seçimi.
2. Gelen talepleri onaylama veya reddetme.
3. İptal ve kiralama durumlarının yönetimi.
4. İçeriği tahmin edilemeyen, süreli ve tek kullanımlık QR ile teslim/iade doğrulaması.
5. Teslim ve iade fotoğraflarının saklanması.
6. Hasar veya eksik parça bildirimi.
7. Görüntü hizalama ve fark analizi prototipi.

### Ekipler arası sorumluluk sınırları

Bu modül kullanıcıları ve eşyaları kimlikleriyle (`ID`) referans alır. Kimlik doğrulama, profil, ilan, mesajlaşma ve güven puanı modüllerinin sahipliğini değiştirmez. Entegrasyonda API sözleşmeleri, ortak kimlik türleri ve gerçek ilan sahibi bilgisi kullanılmalıdır.

Demo kimlikleri geliştirme içindir. Gerçek aktör JWT içindeki doğrulanmış bilgilerden alınmalı; okuma ve durum değiştirme izinleri kiracı/ilan sahibi rollerine göre uygulanmalıdır. Veritabanı bağlamı ve migration sorumluluğu dört branch birleştirilmeden önce ekipçe kararlaştırılmalıdır.

### Mevcut durum

| İş | Durum |
| --- | --- |
| Rezervasyon iş kuralları ve API | Uygulandı; test edildi |
| PostgreSQL eşlemesi ve dört EF migration | Uygulandı; canlı yerel veritabanında doğrulandı |
| Flutter formu, listeler ve demo onay/ret | Uygulandı; temel akışlar telefonda denendi |
| Süreli, tek kullanımlık QR ve teslim–iade kayıtları | Uygulandı; temel telefon akışı ve otomatik kontroller mevcut |
| Fotoğraf yükleme ve hasar bildirimi | Uygulandı; kayıtların korunması doğrulandı |
| Görüntü karşılaştırma | Prototip; ışık/hizalama iyileştirmeleri ve değerlendirme aracı mevcut, gerçek çekimlerde doğruluk sorunu sürüyor |
| JWT/ilan sahibi entegrasyonu ve birleşim sonrası uçtan uca test | Kalan iş |

Durum geçişi: `Pending → Approved → Active → Completed`. İptal ve ret akışlarında `Cancelled` ve `Rejected` durumları kullanılır. Hangi geçişlerin izinli olduğunu backend iş kuralları belirler.

Güncel teknik ayrıntılar ve tarihli test sonuçları: [Modül devir belgesi](module-handoff.md).

## English

### Scope

1. Reservation requests and date selection.
2. Approval or rejection of incoming requests.
3. Cancellation and rental lifecycle management.
4. Delivery/return verification with unpredictable, expiring, single-use QR tokens.
5. Storage of delivery and return photos.
6. Damage or missing-part reports.
7. Image-registration and difference-analysis prototype.

### Ownership boundaries

This module references users and items by their identifiers (`ID`). It does not take ownership of authentication, profiles, listings, messaging or trust scores. Integration must use API contracts, agreed identifier types and actual listing-owner data.

Demo identities are development-only. The actor must be derived from verified JWT claims, with read and status-change permissions enforced for the renter/listing owner. Agree on the database context and migration ownership before merging the four branches.

### Current status

| Work | Status |
| --- | --- |
| Reservation domain rules and API | Implemented and tested |
| PostgreSQL mappings and four EF migrations | Implemented and verified against the live local database |
| Flutter form, lists and demo approval/rejection | Implemented; core workflows exercised on a phone |
| Expiring, single-use QR and delivery/return records | Implemented; core phone workflow and automated checks available |
| Photo uploads and damage reports | Implemented; persistence verified |
| Image comparison | Prototype with lighting/registration improvements and an evaluation tool; accuracy issues remain on independent real captures |
| JWT/listing-owner integration and post-merge end-to-end tests | Remaining work |

Lifecycle: `Pending → Approved → Active → Completed`. Cancellation and rejection use `Cancelled` and `Rejected`. Backend domain rules determine the permitted transitions.

See the [module handoff document](module-handoff.md) for current technical details and dated verification results.
