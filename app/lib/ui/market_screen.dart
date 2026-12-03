import 'package:flutter/material.dart';

import '../models/edition.dart';
import '../models/markets.dart';
import '../theme/look.dart';
import 'flash_route.dart';
import 'format.dart';
import 'story_sheet.dart';
import 'widgets.dart';

/// One market's bottom tab: Indian, US or Commodities & Crypto (Forex has
/// its own screen with the calendar, which shows [MarketNews] on top).
class MarketScreen extends StatelessWidget {
  const MarketScreen({super.key, required this.market});
  final Market market;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final look = Look.of(context);
    final edition = app.edition;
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
            if (edition != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
                child: Text(
                  app.viewingArchive
                      ? 'From the archive: ${editionStamp(edition)}'
                      : app.offline
                          ? 'Offline, showing ${editionStamp(edition)}'
                          : '${edition.title} · updated ${clock(edition.generatedAt)}',
                  style: look.body(12.5),
                ),
              ),
            MarketNews(market: market),
          ],
        ),
      ),
    );
  }
}

/// A market's numbers from the edition snapshot, today's index moves (tap
/// one to see only its stories) and the market's stories.
class MarketNews extends StatefulWidget {
  const MarketNews({super.key, required this.market});
  final Market market;

  @override
  State<MarketNews> createState() => _MarketNewsState();
}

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
    final stories = m.stories(edition);
    final moves = indexMoves(m, stories);
    final only = moves.any((x) => x.label == _only) ? _only : null;
    final shown = only == null
        ? stories
        : moves.firstWhere((x) => x.label == only).stories;
    final accent = look.section(m.sectionId);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Ticker(items: m.numbers(edition), editionDate: edition.date),
      if (moves.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 8),
          child: Text("TODAY'S MOVES", style: look.label(10.5, color: accent)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            for (final x in moves)
              _MoveChip(
                move: x,
                selected: x.label == only,
                onTap: () => setState(() => _only = x.label == only ? null : x.label),
              ),
          ]),
        ),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 6, 4),
        child: Row(children: [
          Expanded(
            child: Text(
              only == null ? '${m.title.toUpperCase()} NEWS' : '$only · ${shown.length} ${shown.length == 1 ? 'STORY' : 'STORIES'}',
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
        EmptySection(text: 'No ${m.title} news in this edition.')
      else
        for (final (i, st) in shown.indexed)
          StoryTile(
            key: ValueKey('${edition.editionId}/${m.name}/${st.id}'),
            story: st,
            editionDate: edition.date,
            showPhoto: i == 0 && only == null && Market.ofSection(st.sectionId) == m,
            onTap: () => showStory(context, st, edition),
          ),
    ]);
  }
}

/// "● BANK NIFTY ▼ 3": one index, its strongest level and its stories.
class _MoveChip extends StatelessWidget {
  const _MoveChip({required this.move, required this.selected, required this.onTap});
  final IndexMove move;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final c = look.impact(move.level);
    final n = move.stories.length;
    return Semantics(
      button: true,
      selected: selected,
      label: '${move.label}: ${move.level} impact, likely ${move.dir}, $n ${n == 1 ? 'story' : 'stories'}',
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.fromLTRB(9, 6, 10, 6),
            decoration: BoxDecoration(
              color: c.withValues(alpha: selected ? 0.34 : 0.14),
              border: Border.all(color: c.withValues(alpha: selected ? 1 : 0.55), width: selected ? 1.6 : 1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Text('${move.label.toUpperCase()} ${move.arrow}', style: look.label(11.5, color: look.ink)),
              const SizedBox(width: 6),
              Text('$n', style: look.body(11.5, color: look.muted, weight: FontWeight.w600)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The edition's sections that live on News (not on a market tab).
List<Section> newsSections(Edition edition) =>
    [for (final s in edition.sections) if (!marketSectionIds.contains(s.id)) s];
