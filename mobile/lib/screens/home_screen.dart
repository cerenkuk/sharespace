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
      {super.key, required this.api, required this.onLogout, this.itemApi});

  final ApiClient api;
  final ItemApi? itemApi;
  final VoidCallback onLogout;

  @override
  State<HomeScreen> createState() => _HomeState();
}

class _HomeState extends State<HomeScreen> {
  late final ItemApi items = widget.itemApi ?? ItemApi(session: widget.api);
  late final CommunityApi _pushApi = CommunityApi(session: widget.api);
  late final CommunityPush _push = CommunityPush(_pushApi, () {
    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Yeni bildiriminiz var.')));
    }
  });
  late Future<List<ItemSummaryModel>> _discover;
  String _category = 'Tümü';
  String _keyword = '';
  int tab = 0;
  UserProfile? profile;
  List<String> favorites = [];

  @override
  void initState() {
    super.initState();
    _discover = items.searchItems();
    load();
    unawaited(_push.restore());
  }

  @override
  void dispose() {
    unawaited(_push.close());
    _pushApi.close();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final loadedProfile = await widget.api.me();
      final loadedFavorites = await widget.api.favorites();
      if (mounted) {
        setState(() {
          profile = loadedProfile;
          favorites = loadedFavorites;
        });
      }
    } catch (_) {
      // The auth screen already handles login errors. The home page stays usable
      // if an optional profile/favorites request temporarily fails.
    }
  }

  Future<void> open(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    await load();
    if (mounted) setState(() => _discover = items.searchItems());
    await _push.restore();
  }

  Future<void> logout() async {
    await widget.api.clearSession();
    if (mounted) widget.onLogout();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [_dashboard(), _favorites(), _profile()];
    return Scaffold(
      appBar: AppBar(
          title: const Row(children: [
        Icon(Icons.blur_on_rounded, color: spaceBlue),
        SizedBox(width: 8),
        Text('ShareSpace', style: TextStyle(fontWeight: FontWeight.w800))
      ])),
      drawer: _drawer(),
      body: pages[tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab == 2 ? 4 : 0,
        onDestinationSelected: (index) {
          switch (index) {
            case 0:
              setState(() => tab = 0);
            case 1:
              _explore();
            case 2:
              open(CreateItemPage(api: items));
            case 3:
              open(CommunityEntry(session: widget.api));
            case 4:
              setState(() => tab = 2);
          }
        },
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.home_outlined), label: 'Ana sayfa'),
          NavigationDestination(
              icon: Icon(Icons.search_rounded), label: 'Keşfet'),
          NavigationDestination(
              icon: Icon(Icons.add_circle_rounded, color: spaceBlue),
              label: 'Ekle'),
          NavigationDestination(
              icon: Icon(Icons.chat_bubble_outline_rounded), label: 'Mesajlar'),
          NavigationDestination(
              icon: Icon(Icons.person_outline), label: 'Profil'),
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
                child: Text('ShareSpace',
                    style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: spaceInk))),
            Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                child: Text(profile?.fullName ?? 'Paylaşmaya hoş geldin')),
            _menu(Icons.home_outlined, 'Ana sayfa',
                () => setState(() => tab = 0)),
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
            _menu(Icons.history, 'Kiralama geçmişi',
                () => open(RentalHistoryScreen(api: widget.api))),
            const Divider(height: 28),
            _menu(
                Icons.settings_outlined,
                'Ayarlar',
                () => open(SettingsScreen(
                    api: widget.api, onLogout: widget.onLogout))),
          ]))));

  Widget _menu(IconData icon, String title, VoidCallback action) => ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        tileColor: Colors.white.withValues(alpha: .48),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
        leading: Icon(icon, color: const Color(0xff3f5ba9)),
        title: Text(title),
        onTap: () {
          Navigator.pop(context);
          action();
        },
      );

  Widget _dashboard() =>
      ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 28), children: [
        Text('Merhaba, ${profile?.fullName.split(' ').first ?? 'hoş geldin'}',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text('Paylaş, keşfet, birlikte kullan.',
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 14),
        PressableCard(
            color: const Color(0xffeee7fc),
            onTap: () => open(AiAssistantPage(api: items)),
            child: Padding(
                padding: const EdgeInsets.all(18),
                child: Row(children: [
                  Container(
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                          color: const Color(0xff7954bd),
                          borderRadius: BorderRadius.circular(18)),
                      child: const Icon(Icons.auto_awesome_rounded,
                          color: Colors.white, size: 27)),
                  const SizedBox(width: 14),
                  const Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text('Yapay zekâ asistanı',
                            style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: spaceInk)),
                        SizedBox(height: 5),
                        Text('İhtiyacını anlat, uygun eşyaları bulalım.',
                            style: TextStyle(fontSize: 12, height: 1.5)),
                      ])),
                  const Icon(Icons.arrow_outward_rounded,
                      color: Color(0xff7954bd), size: 21),
                ]))),
        const SizedBox(height: 16),
        TextField(
            onChanged: (value) => setState(() => _keyword = value),
            decoration: const InputDecoration(
                hintText: 'Ne arıyorsun?',
                prefixIcon: Icon(Icons.search_rounded),
                suffixIcon: Icon(Icons.tune_rounded))),
        const SizedBox(height: 16),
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
                      Text('İhtiyacın olanı keşfet.\nKullanmadığını paylaş.',
                          style: TextStyle(
                              color: Color(0xffedeaff),
                              height: 1.5,
                              fontSize: 13)),
                      SizedBox(height: 12),
                      Row(children: [
                        Text('Keşfet',
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700)),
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
                      (_category == 'Tümü' || x.categoryName == _category) &&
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
                                    padding: const EdgeInsets.only(right: 8),
                                    child: ChoiceChip(
                                        label: Text(name),
                                        selected: _category == name,
                                        onSelected: (_) =>
                                            setState(() => _category = name),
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
                      TextButton(onPressed: _explore, child: const Text('Tümü'))
                    ]),
                    const SizedBox(height: 10),
                    if (visible.isEmpty)
                      const Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Text(
                              'Aramana uygun ilan yok. Farklı bir kelime deneyebilirsin.')),
                    LayoutBuilder(builder: (context, box) {
                      final width = box.maxWidth < 280
                          ? box.maxWidth
                          : (box.maxWidth - 12) / 2;
                      return Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: visible
                              .map((item) =>
                                  SizedBox(width: width, child: _listing(item)))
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
      onTap: () => open(ItemDetailPage(itemId: item.id)),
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
            if (item.description.startsWith('[DEMO]'))
              const Padding(
                  padding: EdgeInsets.only(bottom: 5),
                  child: Text('DEMO İLAN',
                      style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1,
                          color: Color(0xff7954bd)))),
            Text(item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: spaceInk)),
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

  Widget _favorites() {
    if (favorites.isEmpty) {
      return const Center(child: Text('Henüz favori ilan yok.'));
    }
    return ListView(
      children: favorites
          .map((id) => ListTile(
              leading: const Icon(Icons.favorite, color: Colors.red),
              title: Text('İlan $id'),
              onTap: () => open(ItemDetailPage(itemId: id))))
          .toList(),
    );
  }

  Widget _profile() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        CircleAvatar(
          radius: 44,
          backgroundImage: profile?.photoUrl == null
              ? null
              : NetworkImage(widget.api.resolvePhotoUrl(profile!.photoUrl)),
          child: profile?.photoUrl == null
              ? Text((profile?.fullName.isNotEmpty ?? false)
                  ? profile!.fullName[0].toUpperCase()
                  : '?')
              : null,
        ),
        const SizedBox(height: 12),
        Center(
            child: Text(profile?.fullName ?? '',
                style: Theme.of(context).textTheme.titleLarge)),
        Center(child: Text(profile?.email ?? '')),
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
