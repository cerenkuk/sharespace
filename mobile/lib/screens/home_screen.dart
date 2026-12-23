import '../design/space_avatar.dart';
import '../design/sharespace_logo.dart';
import '../community/notification_page.dart';
import '../community/community_chat.dart';
import '../design/space_design.dart';
import 'dart:async';
import '../community/community_api.dart';
import '../community/community_pages.dart';
import '../item_api.dart';
import '../item_explore_page.dart';
import '../my_items_page.dart';
import '../create_item_page.dart';
import '../ai_assistant_page.dart';
import '../item_detail_page.dart';
import 'package:flutter/material.dart';

import '../models/user_profile.dart';
import '../services/api_client.dart';
import 'user_pages.dart';
import '../reservation_list_page.dart';
import '../incoming_requests_page.dart';
import '../reservation_api.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen(
      {super.key,
      required this.api,
      required this.onLogout,
      this.itemApi,
      this.communityApi});

  final ApiClient api;
  final ItemApi? itemApi;
  final CommunityApi? communityApi;
  final VoidCallback onLogout;

  @override
  State<HomeScreen> createState() => _HomeState();
}

class _HomeState extends State<HomeScreen> with WidgetsBindingObserver {
  late final ItemApi items = widget.itemApi ?? ItemApi(session: widget.api);
  late final CommunityApi _pushApi =
      widget.communityApi ?? CommunityApi(session: widget.api);
  late final CommunityPush _push = CommunityPush(_pushApi, () {
    if (mounted) unawaited(_refreshBadges());
    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Yeni bildiriminiz var.')));
    }
  });
  late Future<List<ItemSummaryModel>> _discover;
  Timer? _badgeTimer;
  StreamSubscription<String>? _readSubscription;
  int _unread = 0;
  int _messages = 0;
  bool _badgesLoading = false;
  bool _badgesPending = false;
  Future<void> _refreshBadges() async {
    if (_badgesLoading) {
      _badgesPending = true;
      return;
    }
    _badgesLoading = true;
    try {
      final result = await _pushApi.object('notifications/unread');
      if (mounted) {
        setState(() {
          _unread = result['total'] as int? ?? 0;
          _messages = result['messages'] as int? ?? 0;
        });
      }
    } catch (_) {
    } finally {
      _badgesLoading = false;
      if (_badgesPending && mounted) {
        _badgesPending = false;
        unawaited(_refreshBadges());
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_refreshBadges());
  }

  bool _openingMessages = false;
  Future<void> _openMessages() async {
    if (_openingMessages) return;
    _openingMessages = true;
    try {
      await open(ConversationEntryPage(api: _pushApi, userId: profile?.id));
    } finally {
      _openingMessages = false;
    }
  }

  String _category = 'Tümü';
  String _keyword = '';
  final _search = TextEditingController();
  int _homeRevision = 0;
  PageStorageBucket _pageStorage = PageStorageBucket();

  void _showHome() {
    setState(() {
      tab = 0;
      _keyword = '';
      _category = 'Tümü';
      _search.clear();
      _pageStorage = PageStorageBucket();
      _homeRevision++;
    });
  }

  int tab = 0;
  UserProfile? profile;
  bool get _isAdmin => profile?.roles.contains('Admin') == true;
  late final Widget _adminDashboard = adminPanel(_pushApi, embedded: true);
  List<String> favorites = [];
  final Map<String, Future<ItemDetailModel>> _favoriteDetails = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _readSubscription = CommunityApi.readChanges.listen((baseUrl) {
      if (baseUrl == _pushApi.baseUrl && mounted) {
        unawaited(_refreshBadges());
      }
    });
    _discover = items.searchItems();
    unawaited(_refreshBadges());
    _badgeTimer =
        Timer.periodic(const Duration(seconds: 15), (_) => _refreshBadges());
    load();
    unawaited(_push.restore());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _badgeTimer?.cancel();
    unawaited(_readSubscription?.cancel());
    _search.dispose();
    unawaited(_push.close());
    if (widget.communityApi == null) _pushApi.close();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final loaded = await widget.api.me();
      if (mounted) setState(() => profile = loaded);
    } catch (_) {}
    try {
      final loaded = await widget.api.favorites();
      if (mounted) {
        setState(() {
          favorites = loaded;
          _favoriteDetails.clear();
        });
      }
    } catch (_) {}
  }

  Future<void> open(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (!mounted) return;
    unawaited(_refreshBadges());
    await load();
    await _refreshBadges();
    if (mounted) setState(() => _discover = items.searchItems());
    try {
      await _push.restore();
    } catch (_) {
      // Notification registration must not break a completed navigation.
    }
  }

  Future<void> logout() async {
    await widget.api.clearSession();
    if (mounted) widget.onLogout();
  }

  @override
  Widget build(BuildContext context) {
    final body = switch (tab) {
      1 => _favorites(),
      2 => _profile(),
      _ => _isAdmin ? _adminDashboard : _dashboard()
    };
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(children: [
          const ShareSpaceLogo(),
          const SizedBox(width: 8),
          const Expanded(
              child: Text('ShareSpace',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19))),
        ]),
        actions: [
          IconButton(
              tooltip: 'Bildirimler',
              onPressed: () => open(NotificationsPage(api: _pushApi)),
              icon: Badge.count(
                  count: _unread,
                  isLabelVisible: _unread > 0,
                  child: const Icon(Icons.notifications_outlined)))
        ],
      ),
      drawer: _drawer(),
      body: PageStorage(
          bucket: _pageStorage,
          child:
              KeyedSubtree(key: ValueKey('$tab-$_homeRevision'), child: body)),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab == 2 ? 4 : 0,
        onDestinationSelected: (index) {
          switch (index) {
            case 0:
              _showHome();
            case 1:
              _explore();
            case 2:
              open(CreateItemPage(api: items));
            case 3:
              _openMessages();
            case 4:
              setState(() => tab = 2);
          }
        },
        destinations: [
          NavigationDestination(
              icon: Icon(Icons.home_outlined), label: 'Ana sayfa'),
          NavigationDestination(
              icon: Icon(Icons.search_rounded), label: 'Keşfet'),
          NavigationDestination(
              icon: Icon(Icons.add_circle_rounded, color: spaceBlue),
              label: 'Ekle'),
          NavigationDestination(
              icon: Badge.count(
                  count: _messages,
                  isLabelVisible: _messages > 0,
                  child: const Icon(Icons.chat_bubble_outline_rounded)),
              label: 'Mesajlar'),
          NavigationDestination(
              icon: SpaceAvatar(
                  radius: 14,
                  url: profile?.photoUrl?.isNotEmpty == true
                      ? widget.api.resolvePhotoUrl(profile!.photoUrl)
                      : null),
              label: 'Profil'),
        ],
      ),
    );
  }

  void _explore() => open(ItemExplorePage(api: items));

  Widget _drawer() => Drawer(
      child: Container(
          decoration: const BoxDecoration(
              gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                Color(0xffa9c9fa),
                Color(0xffcec0ef),
                Color(0xffb9bed3)
              ])),
          child: SafeArea(
              child: ListView(padding: const EdgeInsets.all(16), children: [
            const Padding(
                padding: EdgeInsets.all(16),
                child: Row(children: [
                  ShareSpaceLogo(width: 58, height: 40),
                  SizedBox(width: 8),
                  Expanded(
                      child: Text('ShareSpace',
                          style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: spaceInk),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis))
                ])),
            Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                child: Text(profile?.fullName ?? 'Paylaşmaya hoş geldin')),
            _menu(Icons.home_outlined, 'Ana sayfa', _showHome),
            _menu(Icons.category_outlined, 'Kategorileri keşfet', _explore),
            _menu(Icons.favorite_border, 'Favoriler',
                () => setState(() => tab = 1)),
            _menu(Icons.auto_awesome_outlined, 'İhtiyaca göre ara',
                () => open(AiAssistantPage(api: items))),
            const Divider(height: 28),
            _menu(
                Icons.receipt_long_outlined,
                'Kiralamalarım',
                () => open(ReservationListPage(
                    session: widget.api,
                    api: ReservationApi(
                        baseUrl: widget.api.serverBaseUrl,
                        session: widget.api)))),
            _menu(
                Icons.inbox_outlined,
                'Gelen talepler',
                () => open(IncomingRequestsPage(
                    api: ReservationApi(
                        baseUrl: widget.api.serverBaseUrl,
                        session: widget.api)))),
            _menu(Icons.grid_view_rounded, 'Kullanıcı ilanlarım',
                () => open(MyItemsPage(api: items))),
            _menu(Icons.add_circle_outline, 'İlan ekle',
                () => open(CreateItemPage(api: items))),
            _menu(Icons.forum_outlined, 'Güven ve iletişim',
                () => open(CommunityEntry(session: widget.api))),
            if (_isAdmin)
              _menu(Icons.admin_panel_settings_outlined, 'Yönetici paneli',
                  () => open(adminPanel(_pushApi))),
            _menu(Icons.history, 'Kiralama geçmişi',
                () => open(RentalHistoryScreen(api: widget.api))),
            const Divider(height: 28),
            _menu(
                Icons.settings_outlined,
                'Ayarlar',
                () => open(SettingsScreen(
                    api: widget.api, onLogout: widget.onLogout))),
          ]))));

  Widget _menu(IconData icon, String title, VoidCallback action) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: DecoratedBox(
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                    color: spaceBlue.withValues(alpha: .09),
                    blurRadius: 12,
                    offset: const Offset(0, 4))
              ]),
          child: PressableCard(
            color: Colors.white.withValues(alpha: .76),
            onTap: () {
              Navigator.pop(context);
              action();
            },
            child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                      gradient: const LinearGradient(
                          colors: [Color(0xffd4e6ff), Color(0xffe5d8fa)]),
                      borderRadius: BorderRadius.circular(12)),
                  child: Icon(icon, color: const Color(0xff3f5ba9))),
              title: Text(title,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              trailing: const Icon(Icons.chevron_right_rounded,
                  color: Color(0xff7774a3)),
            ),
          ),
        ),
      );

  Widget _shortcut(
          {required String title,
          required String description,
          required IconData icon,
          required Color accent,
          required Color tint,
          required VoidCallback onTap}) =>
      PressableCard(
          color: tint,
          onTap: onTap,
          child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, color: accent, size: 30),
                    const SizedBox(height: 12),
                    Text(title,
                        style: TextStyle(
                            fontSize: MediaQuery.sizeOf(context).width < 360
                                ? 14
                                : 16,
                            fontWeight: FontWeight.w800,
                            color: spaceInk)),
                    const SizedBox(height: 6),
                    Text(description,
                        style: const TextStyle(fontSize: 12, height: 1.45)),
                  ])));

  Widget _homeShortcuts() => IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
            child: _shortcut(
                title: 'YZ Asistanı',
                description: 'İhtiyacını anlat',
                icon: Icons.auto_awesome_rounded,
                accent: const Color(0xff7954bd),
                tint: const Color(0xffeee7fc),
                onTap: () => open(AiAssistantPage(api: items)))),
        const SizedBox(width: 12),
        Expanded(
            child: _shortcut(
                title: 'Yakınımdakiler',
                description: 'Haritada keşfet',
                icon: Icons.location_on_outlined,
                accent: const Color(0xff496acb),
                tint: const Color(0xffe1eaff),
                onTap: () =>
                    open(ItemExplorePage(api: items, initialMap: true)))),
      ]));

  Widget _dashboard() => ListView(
          key: const PageStorageKey('home-dashboard'),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            Text(
                'Merhaba, ${profile?.fullName.split(' ').first ?? 'hoş geldin'}',
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('Paylaş, keşfet, birlikte kullan.',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 14),
            TextField(
                controller: _search,
                onChanged: (value) => setState(() => _keyword = value),
                decoration: InputDecoration(
                    hintText: 'Ne arıyorsun?',
                    prefixIcon: Icon(Icons.search_rounded),
                    suffixIcon: IconButton(
                        tooltip: 'Gelişmiş filtreleme',
                        onPressed: () {
                          FocusScope.of(context).unfocus();
                          open(ItemExplorePage(
                              api: items,
                              initialKeyword: _search.text,
                              openFilters: true));
                        },
                        icon: const Icon(Icons.tune_rounded)))),
            const SizedBox(height: 14),
            _homeShortcuts(),
            const SizedBox(height: 20),
            PressableCard(
                color: const Color(0xff6264b7),
                onTap: _explore,
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: const BoxDecoration(
                      gradient: LinearGradient(colors: [
                    Color(0xff4e69b1),
                    Color(0xff7b5cae),
                    Color(0xff777b98)
                  ])),
                  child: Row(children: [
                    const Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text('Paylaşmanın gücü',
                              style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  letterSpacing: -.6)),
                          SizedBox(height: 5),
                          Text(
                              'İhtiyacın olanı keşfet.\nKullanmadığını paylaş.',
                              style: TextStyle(
                                  color: Color(0xffedeaff),
                                  height: 1.5,
                                  fontSize: 13)),
                          SizedBox(height: 12),
                          Row(children: [
                            Flexible(
                                child: Text('Keşfet',
                                    style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700))),
                            SizedBox(width: 8),
                            Icon(Icons.arrow_forward_rounded,
                                color: Colors.white, size: 18)
                          ]),
                        ])),
                    Container(
                        width: 70,
                        height: 78,
                        decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .15),
                            borderRadius: BorderRadius.circular(24)),
                        child: const Icon(Icons.widgets_rounded,
                            size: 48, color: Color(0xffe5e7ff))),
                  ]),
                )),
            const SizedBox(height: 20),
            FutureBuilder<List<ItemSummaryModel>>(
                future: _discover,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Padding(
                        padding: EdgeInsets.all(30),
                        child: Center(child: CircularProgressIndicator()));
                  }
                  if (snapshot.hasError) {
                    return Card(
                        child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(children: [
                              const Text('İlanlar şu an yüklenemedi.'),
                              TextButton(
                                  onPressed: () => setState(
                                      () => _discover = items.searchItems()),
                                  child: const Text('Yeniden dene'))
                            ])));
                  }
                  final all = snapshot.data ?? [];
                  final categories = [
                    'Tümü',
                    ...all.map((x) => x.categoryName).toSet()
                  ];
                  final visible = all
                      .where((x) =>
                          (_category == 'Tümü' ||
                              x.categoryName == _category) &&
                          '${x.title} ${x.categoryName} ${x.city}'
                              .toLowerCase()
                              .contains(_keyword.toLowerCase()))
                      .take(8)
                      .toList();
                  return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                                children: categories
                                    .map((name) => Padding(
                                        padding:
                                            const EdgeInsets.only(right: 8),
                                        child: ChoiceChip(
                                            label: Text(name),
                                            selected: _category == name,
                                            onSelected: (_) => setState(
                                                () => _category = name),
                                            showCheckmark: false)))
                                    .toList())),
                        const SizedBox(height: 18),
                        Row(children: [
                          const Expanded(
                              child: Text('Keşfedilecek ilanlar',
                                  style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                      color: spaceInk))),
                          TextButton(
                              onPressed: _explore, child: const Text('Tümü'))
                        ]),
                        const SizedBox(height: 10),
                        if (visible.isEmpty)
                          const Padding(
                              padding: EdgeInsets.symmetric(vertical: 24),
                              child: Text(
                                  'Aramana uygun ilan yok. Farklı bir kelime deneyebilirsin.')),
                        LayoutBuilder(builder: (context, box) {
                          final width = box.maxWidth < 300 ||
                                  MediaQuery.textScalerOf(context).scale(1) >
                                      1.3
                              ? box.maxWidth
                              : (box.maxWidth - 12) / 2;
                          return Wrap(
                              spacing: 12,
                              runSpacing: 12,
                              children: visible
                                  .map((item) => SizedBox(
                                      width: width, child: _listing(item)))
                                  .toList());
                        }),
                      ]);
                }),
            const SizedBox(height: 20),
            PressableCard(
                onTap: () => open(CreateItemPage(api: items)),
                child: const Padding(
                    padding: EdgeInsets.all(18),
                    child: Row(children: [
                      Icon(Icons.add_box_outlined, color: spaceBlue),
                      SizedBox(width: 12),
                      Expanded(
                          child: Text(
                              'Eşyana yeni bir hikâye yaz.\nİlk ilanını ekle.',
                              style: TextStyle(fontWeight: FontWeight.w600))),
                      Icon(Icons.arrow_outward_rounded, size: 20)
                    ]))),
          ]);

  Widget _listing(ItemSummaryModel item) => PressableCard(
      onTap: () => open(ItemDetailPage(itemId: item.id, api: items)),
      child: Padding(
          padding: const EdgeInsets.all(10),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: AspectRatio(
                    aspectRatio: 1.15,
                    child: Container(
                        color: const Color(0xffe6e5f3),
                        child: item.primaryImageUrl == null
                            ? _itemPlaceholder(item)
                            : Image.network(
                                items.resolveImageUrl(item.primaryImageUrl),
                                fit: BoxFit.cover,
                                errorBuilder: (_, error, stack) =>
                                    _itemPlaceholder(item))))),
            const SizedBox(height: 10),
            SizedBox(
                height: 20 * MediaQuery.textScalerOf(context).scale(1),
                child: Text(
                    item.description.startsWith('[DEMO]')
                        ? 'DEMO İLAN'
                        : 'PAYLAŞIMDA',
                    style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                        color: Color(0xff7954bd)))),
            SizedBox(
                height: 42 * MediaQuery.textScalerOf(context).scale(1),
                child: Text(item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: spaceInk))),
            const SizedBox(height: 4),
            Text(item.city,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11)),
            const SizedBox(height: 8),
            Text('${item.dailyPrice.toStringAsFixed(0)} ₺ / gün',
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: spaceBlue)),
          ])));

  Widget _itemPlaceholder(ItemSummaryModel item) {
    final name = item.categoryName.toLowerCase();
    final icon = name.contains('kamp')
        ? Icons.forest_rounded
        : name.contains('kitap')
            ? Icons.menu_book_rounded
            : name.contains('elektronik')
                ? Icons.laptop_mac_rounded
                : Icons.widgets_rounded;
    return Center(child: Icon(icon, size: 58, color: const Color(0xff8589af)));
  }

  Future<void> _removeFavorite(String id) async {
    try {
      await widget.api.toggleFavorite(id, false);
      if (mounted) {
        setState(() {
          favorites.remove(id);
          _favoriteDetails.remove(id);
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Favori güncellenemedi. Tekrar dene.')));
      }
    }
  }

  Widget _favorites() => ListView(
          key: const PageStorageKey('favorite-list'),
          padding: const EdgeInsets.all(20),
          children: [
            Text('Favorilerin',
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text('${favorites.length} kayıtlı ilan'),
            const SizedBox(height: 20),
            if (favorites.isEmpty)
              PressableCard(
                  onTap: _explore,
                  child: const Padding(
                      padding: EdgeInsets.all(24),
                      child: Column(children: [
                        Icon(Icons.favorite_border_rounded,
                            size: 44, color: spaceBlue),
                        SizedBox(height: 12),
                        Text('Beğendiğin ilanlar burada yer alır.'),
                        SizedBox(height: 8),
                        Text('İlanları keşfet',
                            style: TextStyle(fontWeight: FontWeight.w700))
                      ]))),
            for (final id in favorites)
              Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: FutureBuilder<ItemDetailModel>(
                    future: _favoriteDetails.putIfAbsent(
                        id, () => items.getItemDetail(id)),
                    builder: (context, snapshot) {
                      final item = snapshot.data;
                      if (item == null) {
                        return Card(
                            child: ListTile(
                                leading: snapshot.hasError
                                    ? const Icon(Icons.inventory_2_outlined)
                                    : const SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2)),
                                title: Text(snapshot.hasError
                                    ? 'İlan şu anda görüntülenemiyor'
                                    : 'İlan yükleniyor…'),
                                subtitle: snapshot.hasError
                                    ? const Text(
                                        'Yayından kaldırılmış olabilir.')
                                    : null,
                                trailing: IconButton(
                                    tooltip: 'Favorilerden çıkar',
                                    onPressed: () => _removeFavorite(id),
                                    icon: const Icon(Icons.favorite,
                                        color: Colors.pink))));
                      }
                      return PressableCard(
                          onTap: () =>
                              open(ItemDetailPage(itemId: id, api: items)),
                          child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    ClipRRect(
                                        borderRadius: BorderRadius.circular(16),
                                        child: SizedBox(
                                            width: 82,
                                            height: 94,
                                            child: item.imageUrls.isEmpty
                                                ? const ColoredBox(
                                                    color: Color(0xffe5e6f4),
                                                    child: Icon(
                                                        Icons
                                                            .inventory_2_outlined,
                                                        color: spaceBlue))
                                                : Image.network(
                                                    items.resolveImageUrl(
                                                        item.imageUrls.first),
                                                    fit: BoxFit.cover,
                                                    errorBuilder: (_, __,
                                                            ___) =>
                                                        const Icon(Icons
                                                            .broken_image_outlined)))),
                                    const SizedBox(width: 12),
                                    Expanded(
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                          Text(item.title,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 16)),
                                          const SizedBox(height: 6),
                                          Text(
                                              '${item.city} / ${item.district}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  fontSize: 12)),
                                          const SizedBox(height: 10),
                                          Text(
                                              '${item.dailyPrice.toStringAsFixed(0)} ₺ / gün',
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  color: spaceBlue)),
                                          if (!item.isActive)
                                            const Text('Yayında değil')
                                        ])),
                                    IconButton(
                                        tooltip: 'Favorilerden çıkar',
                                        onPressed: () => _removeFavorite(id),
                                        icon: const Icon(Icons.favorite,
                                            color: Colors.pink)),
                                  ])));
                    },
                  )),
          ]);

  Widget _profile() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Center(
            child: SpaceAvatar(
                url: profile?.photoUrl?.isNotEmpty == true
                    ? widget.api.resolvePhotoUrl(profile!.photoUrl)
                    : null)),
        const SizedBox(height: 12),
        Center(
            child: Text(profile?.fullName ?? '',
                textAlign: TextAlign.center,
                softWrap: true,
                style: Theme.of(context).textTheme.titleLarge)),
        Center(
            child: Text(profile?.email ?? '',
                textAlign: TextAlign.center, softWrap: true)),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: () => open(ProfileEditScreen(api: widget.api)),
          icon: const Icon(Icons.edit),
          label: const Text('Profili düzenle'),
        ),
        OutlinedButton.icon(
          onPressed: logout,
          icon: const Icon(Icons.logout),
          label: const Text('Çıkış yap'),
        ),
      ],
    );
  }
}
