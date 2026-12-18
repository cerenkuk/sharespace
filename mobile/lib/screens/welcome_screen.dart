import 'package:flutter/material.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.onContinue});

  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.home_work_rounded,
                    size: 92, color: Color(0xff216b52)),
                const SizedBox(height: 20),
                Text('ShareSpace',
                    style: Theme.of(context)
                        .textTheme
                        .headlineLarge
                        ?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                const Text(
                    'Kullanmadığın eşyaları paylaş, ihtiyacın olanları güvenle kirala.',
                    textAlign: TextAlign.center),
                const SizedBox(height: 32),
                SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                        onPressed: onContinue,
                        child: const Text('Başlayalım'))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
