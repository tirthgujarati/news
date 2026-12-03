import 'package:flutter/material.dart';

import '../models/edition.dart';
import '../models/markets.dart';
import '../theme/look.dart';
import 'flash_route.dart';
import 'format.dart';
import 'story_sheet.dart';
import 'widgets.dart';

/// The US tab (and any market shown on its own): numbers, today's index
/// moves and the market's stories.
class MarketScreen extends StatelessWidget {
  const MarketScreen({super.key, required this.market});
  final Market market;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return Scaffold(
      appBar: AppBar(
        title: Text(market.title),
        actions: const [FlashButton(), SearchButton()],
      ),
      body: RefreshIndicator(
        onRefresh: app.refresh,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            const EditionLine(),
            MarketNews(market: market),
          ],
        ),
      ),
    );
  }
}

/// "Thursday Evening Edition · updated 8:34 PM" (or offline / archive).
class EditionLine extends StatelessWidget {
  const EditionLine({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final edition = app.edition;
    if (edition == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
      child: Text(
        app.viewingArchive
            ? 'From the archive: ${editionStamp(edition)}'
            : app.offline
                ? 'Offline, showing ${editionStamp(edition)}'
                : '${edition.title} · updated ${clock(edition.generatedAt)}',
        style: Look.of(context).body(12.5),
      ),
    );
  }
}

/// A market's numbers from the edition snapshot, today's index moves (tap
/// one to see only its stories) and the market's stories as compact rows.
class MarketNews extends StatefulWidget {
  const MarketNews({super.key, required this.market, this.skip, this.watchlist = false});
  final Market market;

  /// A story shown above already (the lead), left out of the list.
  final String? skip;

  /// Start the moves row with a ⭐ Watchlist chip when companies are starred.
  final bool watchlist;

  @override
  State<MarketNews> createState() => _MarketNewsState();
}

const _watchKey = '⭐';

class _MarketNewsState extends State<MarketNews> {
  String? _only;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final app = context.app;
    final edition = app.edition;
    final m = widget.market;
    if (edition == null) {
      return EmptySection(
          text: app.refreshing ? 'Checking for news…' : 'No edition yet. Pull down to check.');
    }
    final stories = [for (final s in m.stories(edition)) if (s.id != widget.skip) s];
    final moves = indexMoves(m, stories);

    // Stories naming a starred company, from anywhere in the edition.
    final watch = app.watchlist;
    final watched = widget.watchlist && watch.isNotEmpty
        ? [
            for (final s in [...edition.allStories, ...?app.weekend?.weekendSpecial?.stories])
              if (s.symbols.any(watch.contains)) s
          ]
        : null;

    final only = _only == _watchKey && watched != null
        ? _watchKey
        : moves.any((x) => x.label == _only)
            ? _only
            : null;
    final shown = switch (only) {
      null => stories,
      _watchKey => watched!,
      final label => moves.firstWhere((x) => x.label == label).stories,
    };
    final accent = look.section(m.sectionId);
    void pick(String key) => setState(() => _only = key == only ? null : key);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Ticker(items: m.numbers(edition), editionDate: edition.date),
      if (moves.isNotEmpty || watched != null) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 8),
          child: Text("TODAY'S MOVES", style: look.label(10.5, color: accent)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            if (watched != null)
              _WatchChip(count: watched.length, selected: only == _watchKey, onTap: () => pick(_watchKey)),
            for (final x in moves)
              _MoveChip(move: x, selected: x.label == only, onTap: () => pick(x.label)),
          ]),
        ),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 6, 4),
        child: Row(children: [
          Expanded(
            child: Text(
              switch (only) {
                null => m.title.toUpperCase(),
                _watchKey => 'WATCHLIST · ${_stories(shown.length)}',
                final label => '$label · ${_stories(shown.length)}',
              },
              style: look.label(10.5, color: look.ink),
            ),
          ),
          if (only != null)
            TextButton(
              onPressed: () => setState(() => _only = null),
              child: const Text('Show all'),
            ),
        ]),
      ),
      if (shown.isEmpty)
        EmptySection(
            text: only == _watchKey
                ? 'No news names your watchlist companies in this edition.'
                : 'No ${m.title} news in this edition.')
      else
        for (final st in shown)
          StoryTile(
            key: ValueKey('${edition.editionId}/${m.name}/${st.id}'),
            story: st,
            editionDate: edition.date,
            thumbnail: true,
            onTap: () => showStory(context, st, edition),
          ),
    ]);
  }
}

String _stories(int n) => '$n ${n == 1 ? 'STORY' : 'STORIES'}';

/// "● BANK NIFTY ▼ 3": one index, its strongest level and its stories.
class _MoveChip extends StatelessWidget {
  const _MoveChip({required this.move, required this.selected, required this.onTap});
  final IndexMove move;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final n = move.stories.length;
    return _Chip(
      color: look.impact(move.level),
      selected: selected,
      onTap: onTap,
      semantics: '${move.label}: ${move.level} impact, likely ${move.dir}, $n ${n == 1 ? 'story' : 'stories'}',
      lead: null,
      text: '${move.label.toUpperCase()} ${move.arrow}',
      count: n,
    );
  }
}

/// "⭐ WATCHLIST 2": stories about the starred companies.
class _WatchChip extends StatelessWidget {
  const _WatchChip({required this.count, required this.selected, required this.onTap});
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Chip(
        color: watchStar,
        selected: selected,
        onTap: onTap,
        semantics: 'Watchlist: $count ${count == 1 ? 'story' : 'stories'}',
        lead: const Icon(Icons.star_rounded, size: 14, color: watchStar),
        text: 'WATCHLIST',
        count: count,
      );
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.color,
    required this.selected,
    required this.onTap,
    required this.semantics,
    required this.lead,
    required this.text,
    required this.count,
  });
  final Color color;
  final bool selected;
  final VoidCallback onTap;
  final String semantics;
  final Widget? lead;
  final String text;
  final int count;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: semantics,
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.fromLTRB(9, 6, 10, 6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: selected ? 0.34 : 0.14),
              border: Border.all(color: color.withValues(alpha: selected ? 1 : 0.55), width: selected ? 1.6 : 1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              lead ??
                  Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Text(text, style: look.label(11.5, color: look.ink)),
              const SizedBox(width: 6),
              Text('$count', style: look.body(11.5, color: look.muted, weight: FontWeight.w600)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The edition's sections that show on the World tab: World, Built This
/// Week (and the old Money & Markets in archived editions).
List<Section> worldSections(Edition edition) =>
    [for (final s in edition.sections) if (Market.ofSection(s.id) == null) s];

/// The World tab: World and Built This Week as section tabs.
class WorldScreen extends StatefulWidget {
  const WorldScreen({super.key});

  @override
  State<WorldScreen> createState() => _WorldScreenState();
}

class _WorldScreenState extends State<WorldScreen> {
  String _section = 'world';

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final edition = app.edition;
    final sections = edition == null ? const <Section>[] : worldSections(edition);
    final section = sections.where((s) => s.id == _section).firstOrNull ?? sections.firstOrNull;
    return Scaffold(
      appBar: AppBar(
        title: const Text('World'),
        actions: const [FlashButton(), SearchButton()],
      ),
      body: RefreshIndicator(
        onRefresh: app.refresh,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            const EditionLine(),
            if (edition == null || section == null)
              EmptySection(
                  text: app.refreshing ? 'Checking for news…' : 'No edition yet. Pull down to check.')
            else ...[
              SectionTabs(
                sections: sections,
                selected: section.id,
                onSelect: (id) => setState(() => _section = id),
              ),
              if (section.stories.isEmpty)
                const EmptySection()
              else
                for (final st in section.stories)
                  StoryTile(
                    key: ValueKey('${edition.editionId}/world/${st.id}'),
                    story: st,
                    editionDate: edition.date,
                    thumbnail: true,
                    onTap: () => showStory(context, st, edition),
                  ),
            ],
          ],
        ),
      ),
    );
  }
}
