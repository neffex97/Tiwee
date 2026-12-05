import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Top-level destinations in the adaptive app shell.
enum AppDestination {
  home,
  saved,
  playlists,
  settings;

  String get label {
    switch (this) {
      case AppDestination.home:
        return 'Home';
      case AppDestination.saved:
        return 'Saved';
      case AppDestination.playlists:
        return 'Playlists';
      case AppDestination.settings:
        return 'Settings';
    }
  }

  IconData get icon {
    switch (this) {
      case AppDestination.home:
        return Icons.home_outlined;
      case AppDestination.saved:
        return Icons.star_border_rounded;
      case AppDestination.playlists:
        return Icons.playlist_play_outlined;
      case AppDestination.settings:
        return Icons.settings_outlined;
    }
  }

  IconData get selectedIcon {
    switch (this) {
      case AppDestination.home:
        return Icons.home;
      case AppDestination.saved:
        return Icons.star_rounded;
      case AppDestination.playlists:
        return Icons.playlist_play;
      case AppDestination.settings:
        return Icons.settings;
    }
  }
}

/// Selected top-level destination in the adaptive app shell.
class AppDestinationNotifier extends Notifier<AppDestination> {
  @override
  AppDestination build() => AppDestination.home;

  // ignore: use_setters_to_change_properties
  void select(AppDestination destination) => state = destination;
}

final appDestinationProvider =
    NotifierProvider<AppDestinationNotifier, AppDestination>(
  AppDestinationNotifier.new,
);
