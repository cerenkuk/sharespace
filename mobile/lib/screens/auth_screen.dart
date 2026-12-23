import '../design/password_input.dart';
import '../design/sharespace_logo.dart';
import 'package:flutter/material.dart';

import '../services/api_client.dart';
import 'password_reset_screen.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.api,
    required this.onSuccess,
  });

  final ApiClient api;
  final VoidCallback onSuccess;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final nameController = TextEditingController();

  bool isRegisterMode = false;
  bool isBusy = false;
  String? errorMessage;

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    nameController.dispose();
    super.dispose();
  }

  Future<void> _google() async {
    if (isBusy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      isBusy = true;
      errorMessage = null;
    });
    try {
      await widget.api.signInWithGoogle();
      if (mounted) widget.onSuccess();
    } catch (error) {
      if (mounted) {
        setState(() =>
            errorMessage = error.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => isBusy = false);
    }
  }

  Future<void> submit() async {
    FocusScope.of(context).unfocus();
    final email = emailController.text.trim();
    final password = passwordController.text;
    final name = nameController.text.trim();
    if (!email.contains('@') || !email.contains('.')) {
      setState(() => errorMessage = 'Geçerli bir e-posta adresi girin.');
      return;
    }
    if (password.length < 8 ||
        !password.contains(RegExp(r'[A-Z]')) ||
        !password.contains(RegExp(r'[a-z]')) ||
        !password.contains(RegExp(r'[0-9]'))) {
      setState(() => errorMessage =
          'Şifre en az 8 karakter olmalı; büyük harf, küçük harf ve rakam içermeli.');
      return;
    }
    if (isRegisterMode && name.isEmpty) {
      setState(() => errorMessage = 'Ad soyad boş bırakılamaz.');
      return;
    }
    setState(() {
      isBusy = true;
      errorMessage = null;
    });

    try {
      if (isRegisterMode) {
        await widget.api.register(
          email,
          password,
          name,
        );
      } else {
        await widget.api.login(
          email,
          password,
        );
      }

      if (mounted) widget.onSuccess();
    } catch (error) {
      if (mounted) {
        setState(() {
          errorMessage = error.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => isBusy = false);
    }
  }

  void toggleMode() {
    setState(() {
      isRegisterMode = !isRegisterMode;
      errorMessage = null;
    });
  }

  void showPasswordResetInfo() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PasswordResetScreen(
          api: widget.api,
          initialEmail: emailController.text,
        ),
      ),
    );
  }

  void insertAtSymbol() {
    final value = emailController.value;
    final selection = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: value.text.length);
    final text = value.text.replaceRange(selection.start, selection.end, '@');
    emailController.value = value.copyWith(
      text: text,
      selection: TextSelection.collapsed(offset: selection.start + 1),
      composing: TextRange.empty,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(
                MediaQuery.sizeOf(context).width < 360 ? 12 : 24),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: EdgeInsets.all(
                    MediaQuery.sizeOf(context).width < 360 ? 16 : 24),
                decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .65),
                    borderRadius: BorderRadius.circular(32),
                    border:
                        Border.all(color: Colors.white.withValues(alpha: .8))),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: ShareSpaceLogo(width: 160, height: 98)),
                    const SizedBox(height: 12),
                    Text(
                      'ShareSpace',
                      textAlign: TextAlign.center,
                      style:
                          Theme.of(context).textTheme.headlineMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                    ),
                    Text(
                      isRegisterMode
                          ? 'Yeni hesap oluştur'
                          : 'Hesabına giriş yap',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    const Text('Daha az satın al, daha çok paylaş.',
                        textAlign: TextAlign.center),
                    const SizedBox(height: 28),
                    if (isRegisterMode) ...[
                      TextField(
                        controller: nameController,
                        textCapitalization: TextCapitalization.words,
                        keyboardType: TextInputType.text,
                        autocorrect: true,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Ad soyad',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: emailController,
                      // Text input keeps the Turkish keyboard available on the
                      // emulator. The suffix button makes @ available even when
                      // the emulator keyboard layout hides the symbol.
                      keyboardType: TextInputType.text,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: 'E-posta',
                        prefixIcon: const Icon(Icons.email_outlined),
                        suffixIcon: IconButton(
                          onPressed: insertAtSymbol,
                          tooltip: '@ ekle',
                          icon: const Icon(Icons.alternate_email),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    PasswordInput(
                      controller: passwordController,
                      label: 'Şifre',
                      helper: 'En az 8 karakter; büyük/küçük harf ve rakam.',
                      enabled: !isBusy,
                      onSubmitted: (_) => isBusy ? null : submit(),
                    ),
                    if (errorMessage != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          errorMessage!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: isBusy ? null : submit,
                      child: Text(
                        textAlign: TextAlign.center,
                        isBusy
                            ? 'Bekleyin...'
                            : isRegisterMode
                                ? 'Kayıt ol'
                                : 'Giriş yap',
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                        onPressed: isBusy ? null : _google,
                        icon: const Icon(Icons.account_circle_outlined),
                        label: const Text('Google ile devam et',
                            textAlign: TextAlign.center)),
                    TextButton(
                      onPressed: isBusy ? null : toggleMode,
                      child: Text(
                        textAlign: TextAlign.center,
                        isRegisterMode ? 'Zaten hesabım var' : 'Hesap oluştur',
                      ),
                    ),
                    if (!isRegisterMode)
                      TextButton(
                        onPressed: isBusy ? null : showPasswordResetInfo,
                        child: const Text('Şifremi unuttum'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
