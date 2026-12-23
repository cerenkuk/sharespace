import 'services/device_bridge.dart';
import 'item_detail_page.dart';
import 'item_api.dart';
import 'design/space_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'screens/welcome_screen.dart';
import 'services/api_client.dart';

void main() => runApp(const ShareSpaceApp());

class ShareSpaceApp extends StatefulWidget {
  const ShareSpaceApp({this.animateBackground = true, this.session, super.key});
  final ApiClient? session;
  final bool animateBackground;

  @override
  State<ShareSpaceApp> createState() => _ShareSpaceAppState();
}

enum _AppPage { loading, welcome, auth, home }

class _ShareSpaceAppState extends State<ShareSpaceApp> {
  late final api = widget.session ?? ApiClient();
  _AppPage page = _AppPage.loading;
  final _navigator = GlobalKey<NavigatorState>();
  String? _pendingListing;
  void _receiveLink(String link) {
    final id = listingIdFromLink(link);
    if (id == null) return;
    _pendingListing = id;
    _openPendingListing();
  }

  void _openPendingListing() {
    if (_pendingListing == null || page != _AppPage.home) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          page != _AppPage.home ||
          _pendingListing == null ||
          _navigator.currentState == null) {
        return;
      }
      final id = _pendingListing!;
      _pendingListing = null;
      _navigator.currentState!.push(MaterialPageRoute(
          builder: (_) =>
              ItemDetailPage(itemId: id, api: ItemApi(session: api))));
    });
  }

  void _goHome() {
    if (!mounted) return;
    setState(() => page = _AppPage.home);
    _openPendingListing();
  }

  @override
  void dispose() {
    DeviceBridge.stopListening();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _restoreSession();
    DeviceBridge.listen(_receiveLink).catchError((_) {});
  }

  Future<void> _restoreSession() async {
    final hasSession = await api.hasSession();
    if (hasSession) {
      try {
        await api.me();
        _goHome();
        return;
      } on SessionExpiredException {
        await api.clearSession();
      } catch (_) {
        // An unavailable backend must not sign the user out.
        _goHome();
        return;
      }
    }
    if (mounted) setState(() => page = _AppPage.welcome);
  }

  Future<void> _continueFromWelcome() async {
    setState(() => page = _AppPage.auth);
  }

  void _logout() {
    setState(() => page = _AppPage.auth);
  }

  @override
  Widget build(BuildContext context) {
    Widget home;
    switch (page) {
      case _AppPage.loading:
        home = const Scaffold(body: Center(child: CircularProgressIndicator()));
      case _AppPage.welcome:
        home = WelcomeScreen(onContinue: _continueFromWelcome);
      case _AppPage.auth:
        home = AuthScreen(api: api, onSuccess: _goHome);
      case _AppPage.home:
        home = HomeScreen(api: api, onLogout: _logout);
    }
    return MaterialApp(
      navigatorKey: _navigator,
      debugShowCheckedModeBanner: false,
      title: 'ShareSpace',
      locale: const Locale('tr', 'TR'),
      supportedLocales: const [Locale('tr', 'TR'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: spaceTheme(),
      builder: (context, child) => SpaceBackground(
          animate: widget.animateBackground,
          child: child ?? const SizedBox.shrink()),
      home: home,
    );
  }
}
