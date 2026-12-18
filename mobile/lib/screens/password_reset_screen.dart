import 'package:flutter/material.dart';

import '../services/api_client.dart';

class PasswordResetScreen extends StatefulWidget {
  const PasswordResetScreen(
      {super.key, required this.api, this.initialEmail = ''});

  final ApiClient api;
  final String initialEmail;

  @override
  State<PasswordResetScreen> createState() => _PasswordResetScreenState();
}

class _PasswordResetScreenState extends State<PasswordResetScreen> {
  late final TextEditingController email =
      TextEditingController(text: widget.initialEmail);
  final token = TextEditingController();
  final password = TextEditingController();
  bool requested = false;
  bool busy = false;
  String? message;

  Future<void> requestToken() async {
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final developmentToken =
          await widget.api.requestPasswordReset(email.text);
      setState(() {
        requested = true;
        if (developmentToken != null) {
          token.text = developmentToken;
          message = 'Geliştirme ortamı kodu otomatik dolduruldu.';
        } else {
          message = 'E-posta adresin kayıtlıysa yenileme kodu gönderildi.';
        }
      });
    } catch (error) {
      setState(
          () => message = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> reset() async {
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await widget.api.resetPassword(
          email: email.text, token: token.text, newPassword: password.text);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Şifren güncellendi.')));
        Navigator.pop(context);
      }
    } catch (error) {
      setState(
          () => message = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    email.dispose();
    token.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Şifremi unuttum')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
              controller: email,
              keyboardType: TextInputType.text,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'E-posta')),
          const SizedBox(height: 12),
          FilledButton(
              onPressed: busy ? null : requestToken,
              child: const Text('Yenileme kodu iste')),
          if (requested) ...[
            const SizedBox(height: 20),
            TextField(
                controller: token,
                decoration: const InputDecoration(labelText: 'Yenileme kodu')),
            const SizedBox(height: 12),
            TextField(
                controller: password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Yeni şifre')),
            const SizedBox(height: 12),
            FilledButton(
                onPressed: busy ? null : reset,
                child: const Text('Şifreyi güncelle')),
          ],
          if (message != null)
            Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(message!, textAlign: TextAlign.center)),
        ],
      ),
    );
  }
}
