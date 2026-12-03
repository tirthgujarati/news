/// The four markets, and which impact chips and snapshot numbers belong to
/// each. Indian and US have a bottom tab each; Forex and Commodities & Crypto
/// share the Forex tab. Index names match schema/edition.schema.json
/// ($defs/index_name); a test checks the two lists agree.
library;

import 'edition.dart';

const indianIndices = [
  'NIFTY 50', 'SENSEX', 'BANK NIFTY', 'FIN NIFTY', 'NIFTY MIDCAP', 'NIFTY IT',
  'NIFTY PHARMA', 'NIFTY AUTO', 'NIFTY FMCG', 'NIFTY METAL', 'NIFTY ENERGY',
  'NIFTY REALTY', 'PSU BANK',
];
const usIndices = ['S&P 500', 'NASDAQ 100', 'DOW JONES', 'RUSSELL 2000', 'US FUTURES'];
const forexPairs = [
  'USD/INR', 'EUR/USD', 'GBP/USD', 'USD/JPY', 'DXY', 'AUD/USD', 'USD/CAD',
  'USD/CHF', 'NZD/USD', 'USD/CNY',
];
const allIndexNames = [...indianIndices, ...usIndices, ...forexPairs];

enum Market {
  indian(
    title: 'India & Markets',
    tab: 'Indian',
    indices: indianIndices,
    snapshot: ['nifty', 'sensex', 'banknifty', 'finnifty', 'midcap'],
    oldSections: ['india'],
  ),
  us(
    title: 'US Market',
    tab: 'US',
    indices: usIndices,
    snapshot: ['spx', 'nasdaq', 'dow', 'russell', 'us_fut', 'us10y'],
  ),
  forex(
    title: 'Forex',
    tab: 'Forex',
    indices: forexPairs,
    snapshot: ['usdinr', 'eurinr', 'eurusd', 'gbpusd', 'usdjpy', 'dxy', 'fx_reserves'],
    oldSections: ['currency'],
  ),
  commodities(
    title: 'Commodities & Crypto',
    tab: 'Commodities',
    indices: [],
    snapshot: ['gold_usd', 'gold_mcx', 'silver', 'brent', 'wti', 'btc', 'eth'],
  );

  const Market({
    required this.title,
    required this.tab,
    required this.indices,
    required this.snapshot,
    this.oldSections = const [],
  });

  /// Section title in the edition, e.g. "India & Markets".
  final String title;

  /// Short label ("Indian", "Commodities").
  final String tab;

  /// Index or pair names an `index` chip of this market may use.
  final List<String> indices;

  /// Snapshot ids shown on this market's tab, in this order.
  final List<String> snapshot;

  /// Sections that held this market's news before 2026-12-04.
  final List<String> oldSections;

  /// The edition section id ("indian", "us", "forex", "commodities").
  String get sectionId => name;

  /// The market a section belongs to; null for World, Built and the old
  /// mixed Money & Markets (they show on the World tab).
  static Market? ofSection(String id) {
    for (final m in values) {
      if (m.sectionId == id || m.oldSections.contains(id)) return m;
    }
    return null;
  }

  /// The market whose tab shows this chip, or null (rates, economy, a
  /// company outside the Nifty 100...).
  static Market? ofChip(ImpactTag t) => switch (t.on) {
        'index' when indianIndices.contains(t.detail) => indian,
        'index' when usIndices.contains(t.detail) => us,
        'index' when forexPairs.contains(t.detail) => forex,
        'indian_stocks' => indian,
        'us_stocks' => us,
        'rupee' || 'currency' => forex,
        'gold' || 'silver' || 'oil' || 'crypto' => commodities,
        'company' when t.symbol != null => indian,
        _ => null,
      };

  /// This market's stories in [edition]: its own section first, then other
  /// stories whose chips move it (highest importance first).
  List<Story> stories(Edition edition) {
    final own = [
      for (final s in edition.sections)
        if (s.id == sectionId || oldSections.contains(s.id)) ...s.stories
    ];
    final ids = {for (final s in own) s.id};
    final others = [
      for (final s in edition.allStories)
        if (!ids.contains(s.id) && s.impact.any((t) => ofChip(t) == this)) s
    ]..sort((a, b) => b.importance.compareTo(a.importance));
    return [...own, ...others];
  }

  /// This market's snapshot numbers, in [snapshot] order.
  List<SnapshotItem> numbers(Edition edition) {
    final byId = {for (final s in edition.snapshot) s.id: s};
    return [for (final id in snapshot) ?byId[id]];
  }
}


/// One index (or pair, or commodity) and how today's stories push it.
class IndexMove {
  IndexMove(this.label);

  /// As shown on the chip: "BANK NIFTY", "USD/INR", "Gold".
  final String label;

  /// Strongest level among its chips.
  String level = 'low';

  /// "up", "down", or "mixed" when the stories disagree.
  String? _dir;
  String get dir => _dir ?? 'mixed';

  final stories = <Story>[];

  int get rank => switch (level) { 'high' => 0, 'medium' => 1, _ => 2 };

  String get arrow => switch (dir) { 'up' => '▲', 'down' => '▼', _ => '±' };

  void _add(ImpactTag t, Story s) {
    if (t.rank < rank) level = t.level;
    _dir = stories.isEmpty ? t.dir : (_dir == t.dir ? _dir : 'mixed');
    if (!stories.contains(s)) stories.add(s);
  }
}

/// The market's chips across [stories], one per index: strongest first, then
/// by how many stories move it.
List<IndexMove> indexMoves(Market m, Iterable<Story> stories) {
  final moves = <String, IndexMove>{};
  for (final s in stories) {
    for (final t in s.impact) {
      if (Market.ofChip(t) != m) continue;
      moves.putIfAbsent(t.label, () => IndexMove(t.label))._add(t, s);
    }
  }
  return moves.values.toList()
    ..sort((a, b) {
      final r = a.rank.compareTo(b.rank);
      return r != 0 ? r : b.stories.length.compareTo(a.stories.length);
    });
}

/// The chip in the older terms the Flash meter and heat map use: index
/// chips become Nifty / US stocks / rupee / currency chips with the same
/// meaning (USD/INR up = rupee down).
ImpactTag flashView(ImpactTag t) {
  if (t.on != 'index') return t;
  final d = t.detail;
  String flip(String dir) => switch (dir) { 'up' => 'down', 'down' => 'up', _ => dir };
  ImpactTag as(String on, String? detail, {bool inverted = false}) => ImpactTag(
        on: on,
        detail: detail,
        level: t.level,
        dir: inverted ? flip(t.dir) : t.dir,
        why: t.why,
        companies: t.companies,
      );
  return switch (d) {
    'NIFTY 50' || 'SENSEX' => as('indian_stocks', null),
    _ when indianIndices.contains(d) => as('indian_stocks', d),
    _ when usIndices.contains(d) => as('us_stocks', null),
    'USD/INR' => as('rupee', null, inverted: true),
    'DXY' => as('currency', 'USD'),
    // "EUR/USD": the first currency's move; "USD/JPY": the yen's is inverted.
    _ when d != null && d.endsWith('/USD') => as('currency', d.substring(0, 3)),
    _ when d != null && d.startsWith('USD/') => as('currency', d.substring(4), inverted: true),
    _ => t,
  };
}
