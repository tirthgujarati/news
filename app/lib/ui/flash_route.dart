import 'package:flutter/material.dart';

import 'flash_screen.dart';
import 'search_screen.dart';
import 'widgets.dart';

bool _flashOpen = false;

/// Opens the Flash screen over the current tab (once: a second call while
/// it is open does nothing).
Future<void> openFlash(BuildContext context) async {
  if (_flashOpen) return;
  _flashOpen = true;
  try {
    final flash = context.app.flash;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      settings: const RouteSettings(name: 'flash'),
      builder: (_) => FlashScreen(flash: flash),
    ));
  } finally {
    _flashOpen = false;
  }
}

/// The ⚡ button in every tab's top bar.
class FlashButton extends StatelessWidget {
  const FlashButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Flash',
        icon: const Icon(Icons.bolt),
        onPressed: () => openFlash(context),
      );
}

class SearchButton extends StatelessWidget {
  const SearchButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Search',
        icon: const Icon(Icons.search),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const SearchScreen()),
        ),
      );
}
