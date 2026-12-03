import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsapp/data/settings.dart';
import 'package:newsapp/data/sync.dart';
import 'package:newsapp/main.dart';
import 'package:newsapp/models/edition.dart';
import 'package:newsapp/models/markets.dart';

import 'ui_helpers.dart';

ImpactTag chip(String on, String? detail, {String dir = 'up', String level = 'high', String? symbol}) =>
    ImpactTag(on: on, detail: detail, level: level, dir: dir, why: 'w', symbol: symbol);

void main() {
  final raw = File('test/fixtures/edition_markets.json').readAsStringSync();
  final e = parseEdition(raw);
  List<String> heads(List<Story> s) => [for (final x in s) x.headline.substring(0, 14)];

  test('index names match the schema', () {
    final schema = jsonDecode(File('../schema/edition.schema.json').readAsStringSync());
    expect(allIndexNames, schema[r'$defs']['index_name']['enum']);
    expect(Market.values.map((m) => m.sectionId), ['indian', 'us', 'forex', 'commodities']);
    expect(sectionOrder, [for (final s in e.sections) s.id]);
  });

  test('each chip belongs to one market tab', () {
    expect(Market.ofChip(chip('index', 'BANK NIFTY')), Market.indian);
    expect(Market.ofChip(chip('index', 'RUSSELL 2000')), Market.us);
    expect(Market.ofChip(chip('index', 'USD/JPY')), Market.forex);
    expect(Market.ofChip(chip('oil', 'Brent')), Market.commodities);
    expect(Market.ofChip(chip('crypto', null)), Market.commodities);
    expect(Market.ofChip(chip('indian_stocks', 'Defence')), Market.indian);
    expect(Market.ofChip(chip('company', 'HAL', symbol: 'HAL')), Market.indian);
    expect(Market.ofChip(chip('company', 'Apple')), isNull);
    expect(Market.ofChip(chip('rates', null)), isNull);
    // Older editions.
    expect(Market.ofChip(chip('rupee', null)), Market.forex);
    expect(Market.ofSection('currency'), Market.forex);
    expect(Market.ofSection('india'), Market.indian);
    expect(Market.ofSection('markets'), isNull);
    expect(Market.ofSection('world'), isNull);
    expect(chip('index', 'NIFTY IT', dir: 'down').label, 'NIFTY IT');
  });

  test('Flash reads index chips in its own terms', () {
    final rupee = flashView(chip('index', 'USD/INR', dir: 'up'));
    expect((rupee.on, rupee.dir), ('rupee', 'down')); // dollar up = rupee down
    final yen = flashView(chip('index', 'USD/JPY', dir: 'up'));
    expect((yen.on, yen.detail, yen.dir), ('currency', 'JPY', 'down'));
    final euro = flashView(chip('index', 'EUR/USD', dir: 'down'));
    expect((euro.on, euro.detail, euro.dir), ('currency', 'EUR', 'down'));
    final dxy = flashView(chip('index', 'DXY', dir: 'up'));
    expect((dxy.on, dxy.detail, dxy.dir), ('currency', 'USD', 'up'));
    expect(flashView(chip('index', 'SENSEX')).on, 'indian_stocks');
    expect(flashView(chip('index', 'SENSEX')).detail, isNull);
    expect(flashView(chip('index', 'NIFTY IT')).detail, 'NIFTY IT');
    expect(flashView(chip('index', 'NASDAQ 100')).on, 'us_stocks');
    expect(flashView(chip('gold', null)).on, 'gold');
  });

  test('a market tab: its section first, then stories whose chips move it', () {
    expect(heads(Market.indian.stories(e)), ['Modi urges Raj', 'Sensex ends 85', 'Foreign invest', 'Navy chief say']);
    expect(heads(Market.us.stories(e)), ['Dow rises but ']);
    expect(heads(Market.forex.stories(e)),
        ['Rupee ends 55 ', 'RBI rate panel', 'LNG tanker hit', 'Brent rises ab', 'Foreign invest']);
    expect(heads(Market.commodities.stories(e)),
        ['Brent rises ab', 'Gold climbs ov', 'LNG tanker hit']);
    expect([for (final n in Market.indian.numbers(e)) n.id], ['nifty', 'sensex', 'banknifty']);
    expect([for (final n in Market.commodities.numbers(e)) n.id], ['gold_usd', 'gold_mcx', 'silver', 'brent', 'btc']);
  });

  test("today's moves: strongest first, mixed when stories disagree", () {
    final indian = indexMoves(Market.indian, Market.indian.stories(e));
    expect([for (final m in indian) '${m.label} ${m.level} ${m.dir} ${m.stories.length}'],
        ['NIFTY IT high down 1', 'NIFTY 50 medium mixed 2']);
    final fx = indexMoves(Market.forex, Market.forex.stories(e));
    expect([for (final m in fx) '${m.label} ${m.level} ${m.arrow} ${m.stories.length}'], ['USD/INR high ± 4']);
    final com = indexMoves(Market.commodities, Market.commodities.stories(e));
    expect([for (final m in com) '${m.label} ${m.level} ${m.arrow}'], ['Oil high ▲', 'Gold medium ▲', 'Silver low ▲']);
  });

  group('screens', () {
    late Directory dir;
    setUpAll(loadAppFonts);
    setUp(() async => dir = await Directory.systemTemp.createTemp('markets_test'));
    tearDown(() => dir.delete(recursive: true));

    testWidgets('Indian, US, Forex (3 parts) and World tabs', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      final app = (await tester.runAsync(
          () => makeTestApp(dir, style: AppStyle.paper, theme: ThemeMode.light, extraEditions: [raw])))!;
      await tester.pumpWidget(ApexApp(app: app));
      await tester.pumpAndSettle();
      expect(app.edition!.editionId, '2026-12-04-evening');

      // Indian (opens first): the lead, then India & Markets as compact rows.
      expect(find.textContaining('LNG tanker hit'), findsOneWidget);
      expect(find.text("TODAY'S MOVES"), findsOneWidget);
      expect(find.textContaining(RegExp('bank nifty', caseSensitive: false)), findsOneWidget); // snapshot
      expect(find.textContaining('Modi urges Rajya Sabha'), findsOneWidget);
      expect(find.textContaining('Sensex ends 852'), findsOneWidget);
      expect(find.textContaining('Built This Week'), findsNothing);

      // Tap a move: only its stories; tap "Show all" to go back.
      await tester.tap(find.text('NIFTY IT ▼').first);
      await tester.pumpAndSettle();
      expect(find.text('NIFTY IT · 1 STORY'), findsOneWidget);
      expect(find.textContaining('Foreign investors'), findsNothing);
      await tester.tap(find.text('Show all'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Foreign investors'), findsOneWidget);

      await tester.tap(find.text('US').last);
      await tester.pumpAndSettle();
      expect(find.text('US Market'), findsOneWidget);
      expect(find.text('NASDAQ 100 ▼'), findsWidgets);

      // Forex: Forex | Commodities & Crypto | Calendar.
      await tester.tap(find.text('Forex').last);
      await tester.pumpAndSettle();
      expect(find.text('USD/INR ±'), findsOneWidget);
      expect(find.textContaining('Rupee ends 55 paise'), findsOneWidget);
      await tester.tap(find.textContaining('Commodities & Crypto').first);
      await tester.pumpAndSettle();
      expect(find.text('OIL ▲'), findsWidgets);
      expect(find.textContaining('Gold climbs'), findsOneWidget);
      expect(find.textContaining('Rupee ends 55 paise'), findsNothing);
      await tester.tap(find.text('Calendar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Times in IST'), findsOneWidget);

      // World: World | Built This Week.
      await tester.tap(find.text('World').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('Guterres'), findsOneWidget);
      await tester.tap(find.textContaining('Built This Week'));
      await tester.pumpAndSettle();
      expect(find.textContaining('AWS launches Greenlight'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // The app reopens on the last tab used.
      expect(app.settings.lastTab, 3);
    });
  });
}
