import 'owner_trust_card.dart';
import 'package:flutter/services.dart';
import 'services/device_bridge.dart';
import 'item_reviews_section.dart';
import 'availability.dart';
import 'share_ui.dart';
import 'community/community_api.dart';
import 'community/community_chat.dart';
import 'create_reservation_page.dart';
import 'reservation_api.dart';
import 'package:flutter/material.dart';
import 'design/responsive_form_row.dart';
import 'item_api.dart';

class ItemDetailPage extends StatefulWidget {
  const ItemDetailPage({required this.itemId, this.api, super.key});
  final ItemApi? api;

  final String itemId;

  @override
  State<ItemDetailPage> createState() => _ItemDetailPageState();
}

class _ItemDetailPageState extends State<ItemDetailPage> {
  late final ItemApi _api = widget.api ?? ItemApi();
  ItemDetailModel? _item;
  bool _loading = true;
  String? _error;
  bool _favorite = false;
  bool _favoriteBusy = false;
  bool _chatBusy = false;
  String? _myId;
  Future<void> _share() async {
    final url = '${_api.baseUrl}/ilan/${widget.itemId}';
    try {
      await DeviceBridge.shareListing(_item?.title ?? 'ShareSpace ilanı', url);
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: url));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('İlan bağlantısı kopyalandı.')));
      }
    }
  }

  Future<void> _loadActions() async {
    try {
      final favorites = await _api.session.favorites();
      final me = await _api.session.me();
      if (mounted) {
        setState(() {
          _favorite = favorites.contains(widget.itemId);
          _myId = me.id;
        });
      }
    } catch (_) {}
  }

  Future<void> _toggleFavorite() async {
    setState(() => _favoriteBusy = true);
    try {
      await _api.session.toggleFavorite(widget.itemId, !_favorite);
      if (mounted) setState(() => _favorite = !_favorite);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Favori güncellenemedi. Tekrar dene.')));
      }
    } finally {
      if (mounted) setState(() => _favoriteBusy = false);
    }
  }

  Future<void> _messageOwner() async {
    final item = _item;
    if (item == null || _chatBusy) return;
    setState(() => _chatBusy = true);
    final community =
        CommunityApi(session: _api.session, baseUrl: _api.baseUrl);
    try {
      final me = await community.object('me');
      if (me['id'] == item.ownerId) return;
      final conversation = await community.request('conversations',
          method: 'POST', body: {'peerId': item.ownerId}) as Json;
      final people = await community.list('people');
      final owner = people.where((p) => p['id'] == item.ownerId).firstOrNull;
      if (mounted) {
        await Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => CommunityChat(
                    api: community,
                    id: conversation['id'] as String,
                    name: owner?['name'] as String? ?? 'İlan sahibi',
                    userId: me['id'] as String,
                    initialDraft:
                        'Merhaba, ${item.title} ilanınız hakkında bilgi almak istiyorum.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Sohbet açılamadı. Tekrar dene.')));
      }
    } finally {
      community.closeAfterPendingReads();
      if (mounted) setState(() => _chatBusy = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
    _loadActions();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await _api.getItemDetail(widget.itemId);
      if (!mounted) return;
      setState(() {
        _item = detail;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'İlan detayları yüklenemedi.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = _item;
    final owner = item != null &&
        (item.bookingStatus == 'owner' || _myId == item.ownerId);
    final closed = item != null &&
        (!item.isActive ||
            item.bookingStatus == 'inactive' ||
            item.bookingStatus == 'moderated');
    final bookingLabel = item == null
        ? ''
        : closed
            ? 'İlan şu anda kiralamaya kapalı'
            : owner
                ? 'Bu senin ilanın'
                : item.canReserve
                    ? 'Kirala (${item.dailyPrice.toStringAsFixed(0)} ₺/gün)'
                    : 'Kiralamak için giriş yap';
    return Scaffold(
      appBar: AppBar(
          title: Text(item?.title ?? 'İlan Detayı',
              maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            IconButton(
                tooltip: 'İlanı paylaş',
                onPressed: item == null ? null : _share,
                icon: const Icon(Icons.share_outlined)),
            IconButton(
                tooltip: _favorite ? 'Favorilerden çıkar' : 'Favorilere ekle',
                onPressed:
                    item == null || _favoriteBusy ? null : _toggleFavorite,
                icon: Icon(_favorite ? Icons.favorite : Icons.favorite_border,
                    color: _favorite ? Colors.pink : null)),
          ]),
      bottomNavigationBar: item == null
          ? null
          : SafeArea(
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: item.canReserve
                            ? () => Navigator.of(context).push(
                                MaterialPageRoute(
                                    builder: (_) => CreateReservationPage(
                                        api: ReservationApi(
                                            baseUrl: _api.baseUrl,
                                            session: _api.session),
                                        itemApi: _api,
                                        blockedDates: item.blockedDates,
                                        itemId: item.id,
                                        itemName: item.title)))
                            : null,
                        icon: const Icon(Icons.event_available),
                        label: Text(bookingLabel),
                      ),
                    ),
                  ),
                ),
              ),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null || item == null
              ? Center(child: Text(_error ?? 'Bulunamadı'))
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        if (item.imageUrls.isNotEmpty)
                          AspectRatio(
                            aspectRatio: 16 / 10,
                            child: Container(
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: PageView.builder(
                                itemCount: item.imageUrls.length,
                                itemBuilder: (_, i) => ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: Image.network(
                                    _api.resolveImageUrl(item.imageUrls[i]),
                                    headers: _api.imageHeaders,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, __, ___) => const Center(
                                        child:
                                            Icon(Icons.broken_image, size: 48)),
                                  ),
                                ),
                              ),
                            ),
                          )
                        else
                          Container(
                            height: 180,
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Center(
                                child: Icon(Icons.photo_library_outlined,
                                    size: 48)),
                          ),
                        const SizedBox(height: 16),
                        if (_myId != item.ownerId) ...[
                          OutlinedButton.icon(
                              onPressed: _chatBusy ? null : _messageOwner,
                              icon: const Icon(Icons.chat_bubble_outline),
                              label: Text(_chatBusy
                                  ? 'Sohbet açılıyor…'
                                  : 'İlan sahibine mesaj gönder')),
                          const SizedBox(height: 12),
                        ],
                        OwnerTrustCard(api: _api, ownerId: item.ownerId),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          children: [
                            Chip(label: Text(item.categoryName)),
                            Chip(label: Text('Durum: ${item.condition}')),
                            if (item.ageInMonths != null)
                              Chip(label: Text('${item.ageInMonths} Aylık')),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(item.title,
                            style: Theme.of(context).textTheme.headlineSmall),
                        const SizedBox(height: 6),
                        Text(
                          '${item.city} / ${item.district}',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 14),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: ResponsiveFormRow(
                              children: [
                                Expanded(
                                    child: Column(
                                  children: [
                                    const Text('Günlük Ücret'),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${item.dailyPrice.toStringAsFixed(0)} ₺',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(
                                              fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                )),
                                const SizedBox(width: 16),
                                Expanded(
                                    child: Column(
                                  children: [
                                    const Text('Depozito'),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${item.depositAmount.toStringAsFixed(0)} ₺',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(
                                              fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                )),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text('Açıklama',
                            style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 6),
                        Text(item.description.isEmpty
                            ? 'Açıklama girilmemiş.'
                            : item.description),
                        const SizedBox(height: 18),
                        Card(
                            child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text('Müsaitlik',
                                          style: TextStyle(
                                              fontWeight: FontWeight.w800)),
                                      const SizedBox(height: 8),
                                      Text(closed
                                          ? 'İlan kiralamaya kapalı'
                                          : nextAvailableDay(
                                                      item.blockedDates) ==
                                                  istanbulToday()
                                              ? 'Takvim bugün boş'
                                              : 'İlk müsait gün: ${friendlyDate(nextAvailableDay(item.blockedDates).toIso8601String())}'),
                                      const SizedBox(height: 6),
                                      Text(closed
                                          ? 'Bu ilan için şu anda yeni talep gönderilemez.'
                                          : owner
                                              ? 'Bu senin ilanın; kendi ilanını kiralayamazsın. Diğer kullanıcılar boş günler için talep gönderebilir.'
                                              : 'Dolu/kapalı aralıklar dışındaki ileri tarihler için talep gönderebilirsin. Başlangıç ve iade günleri dahildir.'),
                                    ]))),
                        const SizedBox(height: 12),
                        ItemReviewsSection(api: _api, itemId: item.id),
                        const SizedBox(height: 16),
                        Text('Dolu / Kapalı Tarihler',
                            style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 6),
                        if (item.unavailableRanges.isEmpty)
                          Text(closed
                              ? 'İlan yeniden açılana kadar rezervasyon alınmaz.'
                              : 'Takvimde kayıtlı dolu/kapalı gün bulunmuyor.')
                        else
                          ...item.unavailableRanges.map(
                            (r) => ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.block, size: 18),
                              title: Text(r),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
    );
  }
}
