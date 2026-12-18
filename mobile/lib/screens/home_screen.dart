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
  const HomeScreen({super.key, required this.api, required this.onLogout});

  final ApiClient api;
  final VoidCallback onLogout;

  @override
  State<HomeScreen> createState() => _HomeState();
}

class _HomeState extends State<HomeScreen> {
  late final ItemApi items = ItemApi(session: widget.api);
  int tab = 0;
  UserProfile? profile;
  List<String> favorites = [];

  @override
  void initState() {
    super.initState();
    load();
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
  }

  Future<void> logout() async {
    await widget.api.clearSession();
    if (mounted) widget.onLogout();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [_dashboard(), _favorites(), _profile()];
    return Scaffold(
      appBar: AppBar(title: const Text('ShareSpace')),
      body: pages[tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (index) => setState(() => tab = index),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.home_outlined), label: 'Ana sayfa'),
          NavigationDestination(
              icon: Icon(Icons.favorite_border), label: 'Favoriler'),
          NavigationDestination(
              icon: Icon(Icons.person_outline), label: 'Profil'),
        ],
      ),
    );
  }

  Widget _dashboard() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Merhaba, ${profile?.fullName ?? ''}',
            style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text('ShareSpace hesabını buradan yönetebilirsin.'),
        const SizedBox(height: 24),
        _tile(
            Icons.receipt_long_outlined,
            'Kiralamalarım',
            'Talep, teslim ve iade kayıtların',
            () => open(ReservationListPage(
                api: ReservationApi(
                    baseUrl: widget.api.serverBaseUrl, session: widget.api)))),
        _tile(
            Icons.inbox_outlined,
            'Gelen talepler',
            'İlanlarına gelen talepleri yönet',
            () => open(IncomingRequestsPage(
                api: ReservationApi(
                    baseUrl: widget.api.serverBaseUrl, session: widget.api)))),
        _tile(
            Icons.category_outlined,
            'Kategorileri keşfet',
            'Eşyaları kategorilere göre görüntüle',
            () => open(ItemExplorePage(api: items))),
        _tile(
            Icons.list_alt_outlined,
            'Kullanıcı ilanlarım',
            'İlanlarını ve durumlarını takip et',
            () => open(MyItemsPage(api: items))),
        _tile(
            Icons.forum_outlined,
            'Güven ve iletişim',
            'Mesajlar, değerlendirmeler ve bildirimler',
            () => open(CommunityEntry(session: widget.api))),
        _tile(Icons.add_circle_outline, 'İlan ekle', 'Eşyanı kiralamaya sun',
            () => open(CreateItemPage(api: items))),
        _tile(Icons.search, 'İhtiyaca göre ara', 'Aradığın eşyayı tarif et',
            () => open(AiAssistantPage(api: items))),
        _tile(
            Icons.history,
            'Kiralama geçmişi',
            'Geçmiş kiralamalarını görüntüle',
            () => open(RentalHistoryScreen(api: widget.api))),
        _tile(
            Icons.settings_outlined,
            'Ayarlar',
            'Hesap ve bildirim ayarları',
            () => open(
                SettingsScreen(api: widget.api, onLogout: widget.onLogout))),
      ],
    );
  }

  Widget _tile(
      IconData icon, String title, String subtitle, VoidCallback onTap) {
    return Card(
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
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
