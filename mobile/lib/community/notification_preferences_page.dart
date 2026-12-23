import 'package:flutter/material.dart';
import 'community_api.dart';

class NotificationPreferencesPage extends StatefulWidget {
  const NotificationPreferencesPage({required this.api, super.key});
  final CommunityApi api;
  @override
  State<NotificationPreferencesPage> createState() =>
      _NotificationPreferencesPageState();
}

class _NotificationPreferencesPageState
    extends State<NotificationPreferencesPage> {
  bool _messages = true,
      _rentals = true,
      _reminders = true,
      _loading = true,
      _saving = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.api.object('notification-preferences');
      if (mounted) {
        setState(() {
          _messages = result['messages'] as bool;
          _rentals = result['rentals'] as bool;
          _reminders = result['reminders'] as bool;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Tercihler yüklenemedi.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.api.request('notification-preferences',
          method: 'PUT',
          body: {
            'messages': _messages,
            'rentals': _rentals,
            'reminders': _reminders
          });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Bildirim tercihleri kaydedildi.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Tercihler kaydedilemedi. Tekrar dene.')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Bildirim tercihleri')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: TextButton(
                      onPressed: _load, child: Text('$_error Tekrar dene')))
              : ListView(padding: const EdgeInsets.all(20), children: [
                  const Text('Telefon bildirimleri',
                      style:
                          TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  const Text(
                      'Telefonuna gelecek anlık bildirimleri seç. Uygulama içindeki kayıtlar ve okunmamış işaretleri korunur.'),
                  const SizedBox(height: 16),
                  Card(
                      child: SwitchListTile(
                          title: const Text('Yeni mesajlar'),
                          value: _messages,
                          onChanged: _saving
                              ? null
                              : (v) => setState(() => _messages = v))),
                  Card(
                      child: SwitchListTile(
                          title: const Text('Kiralama ve doğrulamalar'),
                          subtitle: const Text('Talep, onay, teslim ve iade'),
                          value: _rentals,
                          onChanged: _saving
                              ? null
                              : (v) => setState(() => _rentals = v))),
                  Card(
                      child: SwitchListTile(
                          title: const Text('Tarih hatırlatmaları'),
                          value: _reminders,
                          onChanged: _saving
                              ? null
                              : (v) => setState(() => _reminders = v))),
                  const SizedBox(height: 16),
                  FilledButton(
                      onPressed: _saving ? null : _save,
                      child: Text(
                          _saving ? 'Kaydediliyor…' : 'Tercihleri kaydet')),
                ]));
}
