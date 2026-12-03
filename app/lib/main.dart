import 'dart:async';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'app_controller.dart';
import 'background/background.dart';
import 'data/edition_store.dart';
import 'data/photo_cache.dart';
import 'data/remote.dart';
import 'data/settings.dart';
import 'flash/background.dart';
import 'theme/look.dart';
import 'models/markets.dart';
import 'ui/flash_route.dart';
import 'ui/forex_screen.dart';
import 'ui/home_screen.dart';
import 'ui/market_screen.dart';
import 'ui/more_screen.dart';
import 'ui/scope.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Both are disk lookups: run them side by side.
  final (settings, docs) =
      await (Settings.load(), getApplicationDocumentsDirectory()).wait;
  final app = AppController(
    settings: settings,
    store: EditionStore(docs),
    photos: PhotoCache(docs),
    remote: Remote(),
  );
  runApp(ApexApp(app: app));
  // The stored edition shows first; the network check follows inside start().
  unawaited(app.start());
  unawaited(scheduleBackgroundChecks());
}

/// Entry point of the background Flash engine (started by Android for the
/// Telegram listener and the market watcher; see FlashHub.kt).
@pragma('vm:entry-point')
Future<void> flashMain() => runFlashEngine();

class ApexApp extends StatelessWidget {
  const ApexApp({super.key, required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final settings = app.settings;
    // AppScope sits above MaterialApp so story sheets and pushed screens
    // (which live in the Navigator's overlay) can reach the controller too.
    return AppScope(
      app: app,
      child: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => MaterialApp(
          title: 'apex',
          debugShowCheckedModeBanner: false,
          theme: themeFor(settings.style, Brightness.light),
          darkTheme: themeFor(settings.style, Brightness.dark),
          themeMode: settings.themeMode,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(settings.textScale)),
            child: child!,
          ),
          home: const Shell(),
        ),
      ),
    );
  }
}

/// Bottom tabs: News, the four markets, and More (Flash, Week Ahead,
/// Saved, Watchlist, Settings).
const newsTab = 0, forexTab = 3, moreTab = 5;

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int? _tab;
  AppController? _app;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.of(context);
    if (!identical(app, _app)) {
      _app?.newEditionSignal.removeListener(_onNewEdition);
      _app?.tabRequest.removeListener(_onTabRequest);
      _app?.flash.openRequest.removeListener(_onFlashOpen);
      _app = app
        ..newEditionSignal.addListener(_onNewEdition)
        ..tabRequest.addListener(_onTabRequest)
        ..flash.openRequest.addListener(_onFlashOpen);
      _tab ??= app.settings.lastTab.clamp(0, moreTab);
    }
  }

  void _select(int i) {
    _app?.settings.lastTab = i;
    setState(() => _tab = i);
  }

  @override
  void dispose() {
    _app?.newEditionSignal.removeListener(_onNewEdition);
    _app?.tabRequest.removeListener(_onTabRequest);
    _app?.flash.openRequest.removeListener(_onFlashOpen);
    super.dispose();
  }

  void _onTabRequest() {
    final t = _app?.tabRequest.value;
    if (t == null) return;
    _app!.tabRequest.value = null;
    // Close Saved / Archive and the like, then show the tab.
    Navigator.of(context).popUntil((r) => r.isFirst);
    _select(t);
  }

  // A Flash notification was tapped: open Flash (it then opens the event).
  void _onFlashOpen() {
    if (_app?.flash.openRequest.value != null) openFlash(context);
  }

  void _onNewEdition() {
    final title = _app?.edition?.title ?? 'New edition';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('New edition: $title'),
      duration: const Duration(seconds: 3),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final tab = _tab ?? newsTab;
    const screens = [
      HomeScreen(),
      MarketScreen(market: Market.indian),
      MarketScreen(market: Market.us),
      ForexScreen(),
      MarketScreen(market: Market.commodities),
      MoreScreen(),
    ];
    // Each tab's colour: its market's, else the app's accent.
    final accent = switch (tab) {
      1 => look.section('indian'),
      2 => look.section('us'),
      3 => look.section('forex'),
      4 => look.section('commodities'),
      _ => look.section('markets'),
    };
    return Scaffold(
      body: IndexedStack(index: tab, children: screens),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: _select,
        backgroundColor: look.bg,
        indicatorColor: accent.withValues(alpha: 0.22),
        height: 64,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.newspaper_outlined), selectedIcon: Icon(Icons.newspaper), label: 'News'),
          NavigationDestination(icon: Icon(Icons.currency_rupee), label: 'Indian'),
          NavigationDestination(icon: Icon(Icons.attach_money), label: 'US'),
          NavigationDestination(icon: Icon(Icons.currency_exchange), label: 'Forex'),
          NavigationDestination(icon: Icon(Icons.diamond_outlined), selectedIcon: Icon(Icons.diamond), label: 'Commod.'),
          NavigationDestination(icon: Icon(Icons.menu), label: 'More'),
        ],
      ),
    );
  }
}
