import '../design/sharespace_logo.dart';
import 'package:flutter/material.dart';
import '../design/space_design.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.onContinue});
  final VoidCallback onContinue;
  @override
  Widget build(BuildContext context) => Scaffold(
      body: SafeArea(
          child: Center(
              child: SingleChildScrollView(
                  padding: const EdgeInsets.all(28),
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Row(children: [
                              ShareSpaceLogo(width: 48, height: 32),
                              SizedBox(width: 10),
                              Expanded(
                                  child: Text('ShareSpace',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: 23,
                                          fontWeight: FontWeight.w800,
                                          color: spaceInk)))
                            ]),
                            const SizedBox(height: 40),
                            const SpaceArtwork(height: 240),
                            const SizedBox(height: 32),
                            const Text('AZ EŞYA. ÇOK OLASILIK.',
                                style: TextStyle(
                                    letterSpacing: 2,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: spaceBlue)),
                            const SizedBox(height: 16),
                            Text('İhtiyacın kadar\nkirala.\nFazlasını paylaş.',
                                style:
                                    Theme.of(context).textTheme.headlineLarge),
                            const SizedBox(height: 18),
                            const Text(
                                'Bir kamp planı, yeni bir hobi, küçük bir değişiklik. İhtiyacın olan eşya burada seni bekliyor.',
                                style: TextStyle(fontSize: 16, height: 1.6)),
                            const SizedBox(height: 32),
                            FilledButton(
                                onPressed: onContinue,
                                child: const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Flexible(
                                          child: Text('Başlayalım',
                                              textAlign: TextAlign.center)),
                                      SizedBox(width: 16),
                                      Icon(Icons.arrow_forward_rounded)
                                    ])),
                            const SizedBox(height: 16),
                            const Text('Paylaşmanın güzel bir yolu.',
                                textAlign: TextAlign.center),
                          ]))))));
}
