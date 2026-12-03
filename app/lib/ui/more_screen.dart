import 'package:flutter/material.dart';

import '../theme/look.dart';
import 'flash_route.dart';
import 'saved_screen.dart';
import 'settings_screen.dart';
import 'watchlist_screen.dart';
import 'week_ahead_screen.dart';
import 'widgets.dart';

/// The last bottom tab: Flash, Week Ahead, Saved, Watchlist and Settings.
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final app = context.app;
    void push(Widget screen) =>
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    final watch = app.watchlist.length;
    final saved = app.store.saved.length;
    Widget tile(IconData icon, String title, String sub, VoidCallback onTap) => ListTile(
          leading: Icon(icon, color: look.ink),
          title: Text(title, style: look.body(15.5, color: look.ink, weight: FontWeight.w600)),
          subtitle: Text(sub, style: look.body(12.5)),
          trailing: Icon(Icons.chevron_right, color: look.muted),
          onTap: onTap,
        );
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(children: [
        tile(Icons.bolt, 'Flash', 'Fast market news, momentum and the heat map',
            () => openFlash(context)),
        tile(Icons.event, 'Week Ahead', 'Scheduled events for the next 7 days',
            () => push(const WeekAheadScreen())),
        tile(Icons.bookmark, 'Saved', saved == 0 ? 'Stories you save, and the archive' : '$saved saved · archive',
            () => push(const SavedScreen())),
        tile(Icons.star_rounded, 'Watchlist',
            watch == 0 ? 'Star the companies you follow' : '$watch starred companies',
            () => push(const WatchlistScreen())),
        tile(Icons.tune, 'Settings', 'Look, text size, storage, Forex currencies, Flash',
            () => push(const SettingsScreen())),
      ]),
    );
  }
}
