import 'package:flutter/material.dart';
import '../design/password_input.dart';
import '../services/api_client.dart';

class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({required this.api, super.key});
  final ApiClient api;
  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;
  Future<void> _save() async {
    if (_busy) return;
    if (_next.text != _confirm.text) {
      setState(() => _error = 'Yeni şifreler eşleşmiyor.');
      return;
    }
    if (_current.text.isEmpty ||
        _next.text.length < 8 ||
        !_next.text.contains(RegExp('[A-Z]')) ||
        !_next.text.contains(RegExp('[a-z]')) ||
        !_next.text.contains(RegExp('[0-9]'))) {
      setState(() => _error =
          'Mevcut şifreni ve en az 8 karakterli, büyük/küçük harf ve rakam içeren yeni şifreni gir.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.changePassword(_current.text, _next.text);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Şifren güncellendi.')));
        Navigator.pop(context);
      }
    } catch (error) {
      if (mounted) {
        setState(
            () => _error = error.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Şifremi değiştir')),
      body: SafeArea(
          child: Center(
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: ListView(padding: const EdgeInsets.all(20), children: [
                    Card(
                        child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Icon(Icons.password_rounded, size: 44),
                                  const SizedBox(height: 16),
                                  PasswordInput(
                                      controller: _current,
                                      label: 'Mevcut şifre',
                                      enabled: !_busy),
                                  const SizedBox(height: 16),
                                  PasswordInput(
                                      controller: _next,
                                      label: 'Yeni şifre',
                                      enabled: !_busy,
                                      helper:
                                          'En az 8 karakter; büyük/küçük harf ve rakam.'),
                                  const SizedBox(height: 16),
                                  PasswordInput(
                                      controller: _confirm,
                                      label: 'Yeni şifreyi tekrar gir',
                                      enabled: !_busy),
                                  if (_error != null)
                                    Padding(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 12),
                                        child: Text(_error!,
                                            style: TextStyle(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .error))),
                                  const SizedBox(height: 20),
                                  FilledButton(
                                      onPressed: _busy ? null : _save,
                                      child: Text(
                                          _busy
                                              ? 'Güncelleniyor…'
                                              : 'Şifreyi güncelle',
                                          textAlign: TextAlign.center)),
                                ]))),
                  ])))));
}
