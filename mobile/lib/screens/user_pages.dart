import '../design/password_input.dart';
import 'change_password_page.dart';
import '../design/space_avatar.dart';
import '../community/community_api.dart';
import '../community/notification_preferences_page.dart';
import '../rental_detail_page.dart';
import '../share_ui.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/api_client.dart';

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  static const categories = <({IconData icon, String title, String subtitle})>[
    (
      icon: Icons.camera_alt_outlined,
      title: 'Elektronik',
      subtitle: 'Kamera, bilgisayar ve aksesuarlar'
    ),
    (
      icon: Icons.chair_outlined,
      title: 'Ev ve yaşam',
      subtitle: 'Mobilya ve ev eşyaları'
    ),
    (
      icon: Icons.sports_basketball_outlined,
      title: 'Spor',
      subtitle: 'Spor ve kamp ekipmanları'
    ),
    (
      icon: Icons.construction_outlined,
      title: 'Araç ve gereç',
      subtitle: 'Aletler ve günlük kullanım eşyaları'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Kategorileri keşfet')),
      body: ListView.separated(
        padding: const EdgeInsets.all(20),
        itemCount: categories.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, index) {
          final category = categories[index];
          return Card(
            child: ListTile(
              leading: Icon(category.icon),
              title: Text(category.title),
              subtitle: Text(category.subtitle),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                      content: Text(
                          '${category.title} ilanları yakında listelenecek.')),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class UserListingsScreen extends StatelessWidget {
  const UserListingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Kullanıcı ilanlarım')),
      body: const _EmptyState(
        icon: Icons.list_alt_outlined,
        title: 'Henüz ilanınız yok',
        message:
            'İlan yönetimi ve ilan oluşturma ekranı, ilan modülünün API bağlantısı tamamlandığında burada gösterilecek.',
      ),
    );
  }
}

class RentalHistoryScreen extends StatefulWidget {
  const RentalHistoryScreen({super.key, required this.api});

  final ApiClient api;

  @override
  State<RentalHistoryScreen> createState() => _RentalHistoryScreenState();
}

class _RentalHistoryScreenState extends State<RentalHistoryScreen> {
  late Future<List<dynamic>> historyFuture;

  @override
  void initState() {
    super.initState();
    historyFuture = widget.api.rentalHistory();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Kiralama geçmişi')),
      body: FutureBuilder<List<dynamic>>(
        future: historyFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _EmptyState(
              icon: Icons.error_outline,
              title: 'Geçmiş yüklenemedi',
              message:
                  snapshot.error.toString().replaceFirst('Exception: ', ''),
            );
          }
          final items = snapshot.data ?? const [];
          if (items.isEmpty) {
            return const _EmptyState(
              icon: Icons.history,
              title: 'Kiralama geçmişi boş',
              message: 'Tamamlanan kiralamalarınız burada görünecek.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(20),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, index) {
              final item = items[index] as Map<String, dynamic>;
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.inventory_2_outlined),
                  title: Text(item['itemTitle']?.toString() ?? 'İlan'),
                  subtitle: Text(
                      '${friendlyDate(item['startDate'])} – ${friendlyDate(item['endDate'])}\n${rentalStatusLabel(item['status']?.toString() ?? '')}'),
                  trailing: const Icon(Icons.chevron_right),
                  isThreeLine: true,
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => RentalDetailPage(
                              id: item['id'] as String, session: widget.api))),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.api, required this.onLogout});

  final ApiClient api;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ayarlar')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('Profili düzenle'),
              subtitle:
                  const Text('Ad, telefon ve biyografi bilgilerini güncelle'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => ProfileEditScreen(api: api)),
              ),
            ),
          ),
          Card(
              child: ListTile(
                  leading: const Icon(Icons.notifications_outlined),
                  title: const Text('Bildirim tercihleri'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    final community = CommunityApi(session: api);
                    try {
                      await Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) =>
                                  NotificationPreferencesPage(api: community)));
                    } finally {
                      community.close();
                    }
                  })),
          Card(
            child: ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Çıkış yap'),
              onTap: () async {
                await api.clearSession();
                if (context.mounted) onLogout();
              },
            ),
          ),
        ],
      ),
    );
  }
}

class ProfileEditScreen extends StatefulWidget {
  const ProfileEditScreen({super.key, required this.api});

  final ApiClient api;

  @override
  State<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends State<ProfileEditScreen> {
  final nameController = TextEditingController();
  final phoneController = TextEditingController();
  final bioController = TextEditingController();
  bool loading = true;
  bool saving = false;
  bool photoBusy = false;
  String? photoUrl;
  bool googleLinked = false;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      final profile = await widget.api.me();
      nameController.text = profile.fullName;
      phoneController.text = profile.phone ?? '';
      bioController.text = profile.bio ?? '';
      photoUrl = profile.photoUrl;
      googleLinked = profile.googleLinked;
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _linkGoogle() async {
    final password = TextEditingController();
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
                title: const Text('Google hesabını bağla'),
                content: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text(
                      'Aynı e-postaya sahip Google hesabını seç. Önce mevcut ShareSpace şifreni doğrula.'),
                  const SizedBox(height: 16),
                  PasswordInput(
                      controller: password, label: 'ShareSpace şifren'),
                ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, false),
                      child: const Text('Vazgeç')),
                  FilledButton(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: const Text('Google hesabını seç'))
                ]));
    final currentPassword = password.text;
    // The dialog owns its transition; dispose after that transition has completed.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    password.dispose();
    if (confirmed != true || !mounted) return;
    setState(() => photoBusy = true);
    try {
      await widget.api.linkGoogle(currentPassword);
      if (mounted) {
        setState(() => googleLinked = true);
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Google hesabın bağlandı.')));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(error.toString().replaceFirst('Exception: ', ''))));
      }
    } finally {
      if (mounted) setState(() => photoBusy = false);
    }
  }

  Future<void> _pickPhoto() async {
    final picked = await ImagePicker()
        .pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (picked == null) return;
    setState(() => photoBusy = true);
    try {
      photoUrl = await widget.api.uploadProfilePhoto(File(picked.path));
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => photoBusy = false);
    }
  }

  Future<void> _removePhoto() async {
    setState(() => photoBusy = true);
    try {
      await widget.api.removeProfilePhoto();
      if (mounted) setState(() => photoUrl = null);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => photoBusy = false);
    }
  }

  Future<void> _save() async {
    setState(() => saving = true);
    try {
      await widget.api.updateProfile(
        fullName: nameController.text.trim(),
        phone: phoneController.text.trim(),
        bio: bioController.text.trim(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Profil güncellendi.')));
        Navigator.pop(context);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  void dispose() {
    nameController.dispose();
    phoneController.dispose();
    bioController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profili düzenle')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Center(
                  child: SpaceAvatar(
                      radius: 48,
                      url: photoUrl?.isNotEmpty == true
                          ? widget.api.resolvePhotoUrl(photoUrl)
                          : null),
                ),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TextButton.icon(
                        onPressed: photoBusy ? null : _pickPhoto,
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Fotoğraf seç')),
                    if (photoUrl != null)
                      TextButton.icon(
                          onPressed: photoBusy ? null : _removePhoto,
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Kaldır')),
                  ],
                ),
                OutlinedButton.icon(
                    onPressed: googleLinked || photoBusy ? null : _linkGoogle,
                    icon: Icon(googleLinked
                        ? Icons.link
                        : Icons.account_circle_outlined),
                    label: Text(
                        googleLinked
                            ? 'Google hesabı bağlı'
                            : 'Google hesabımı bağla',
                        textAlign: TextAlign.center)),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) =>
                                ChangePasswordPage(api: widget.api))),
                    icon: const Icon(Icons.password_rounded),
                    label: const Text('Şifremi değiştir')),
                const SizedBox(height: 12),
                TextField(
                    controller: nameController,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Ad soyad')),
                const SizedBox(height: 12),
                TextField(
                    controller: phoneController,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Telefon')),
                const SizedBox(height: 12),
                TextField(
                    controller: bioController,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Biyografi')),
                const SizedBox(height: 20),
                FilledButton(
                    onPressed: saving ? null : _save,
                    child: Text(saving ? 'Kaydediliyor...' : 'Kaydet')),
              ],
            ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState(
      {required this.icon, required this.title, required this.message});

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
          child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 60, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 16),
            Text(title,
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center),
          ],
        ),
      )),
    );
  }
}
