import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';

/// Everything the app remembers between launches.
///
/// Thin wrapper over [SharedPreferences] so the providers deal in domain terms
/// (favourites, parental lock) instead of string keys, and so tests can point
/// at mock values.
class PreferencesStore {
  PreferencesStore(this._prefs);

  static const String _favouritesKey = 'favourite_channel_ids';
  static const String _recentsKey = 'recent_channel_ids';
  static const String _allowAdultKey = 'allow_adult_channels';
  static const String _parentalPinKey = 'parental_pin';
  static const String _themePaletteKey = 'theme_palette';
  static const String _playlistsKey = 'custom_playlists';
  static const String _playerMaxHeightKey = 'player_max_height';

  final SharedPreferences _prefs;

  /// Favourite channel ids, oldest first.
  List<String> favouriteIds() =>
      _prefs.getStringList(_favouritesKey) ?? const [];

  Future<void> saveFavouriteIds(Iterable<String> ids) =>
      _prefs.setStringList(_favouritesKey, ids.toList());

  /// Ids of the channels watched last, newest first.
  List<String> recentChannelIds() =>
      _prefs.getStringList(_recentsKey) ?? const [];

  Future<void> saveRecentChannelIds(List<String> ids) =>
      _prefs.setStringList(_recentsKey, ids);

  /// Whether channels flagged as adult are allowed into the catalog.
  ///
  /// Off by default: parental control is only useful if it is the initial
  /// state rather than something a parent has to discover.
  bool allowAdultChannels() => _prefs.getBool(_allowAdultKey) ?? false;

  Future<void> saveAllowAdultChannels({required bool allow}) =>
      _prefs.setBool(_allowAdultKey, allow);

  /// The chosen dark palette.
  ThemePalette themePalette() =>
      ThemePalette.fromName(_prefs.getString(_themePaletteKey));

  Future<void> saveThemePalette(ThemePalette palette) =>
      _prefs.setString(_themePaletteKey, palette.name);

  /// The PIN guarding the adult-channel switch, or null when none is set.
  String? parentalPin() => _prefs.getString(_parentalPinKey);

  Future<void> saveParentalPin(String? pin) => pin == null
      ? _prefs.remove(_parentalPinKey)
      : _prefs.setString(_parentalPinKey, pin);

  /// Maximum playback height preference for video streams (0 for Auto).
  int maxPlaybackHeight() {
    final val = _prefs.getInt(_playerMaxHeightKey) ?? 0;
    return val > 0 ? val : 0;
  }

  Future<void> saveMaxPlaybackHeight(int height) =>
      _prefs.setInt(_playerMaxHeightKey, height > 0 ? height : 0);

  /// User-added playlists in insertion order.
  List<Playlist> playlists() {
    final raw = _prefs.getString(_playlistsKey);
    if (raw == null || raw.isEmpty) return const [];

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List<dynamic>) return const [];

      return decoded
          .map((item) => Playlist.fromJson(item as Map<String, dynamic>))
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  /// Persists [playlists], throwing [StateError] if writing fails.
  Future<void> savePlaylists(List<Playlist> playlists) async {
    final encoded = jsonEncode([
      for (final playlist in playlists) playlist.toJson(),
    ]);
    final previous = _prefs.getString(_playlistsKey);
    var saved = false;
    try {
      saved = await _prefs.setString(_playlistsKey, encoded);
    } catch (_) {
      saved = false;
    }
    if (!saved) {
      try {
        if (previous == null) {
          await _prefs.remove(_playlistsKey);
        } else {
          await _prefs.setString(_playlistsKey, previous);
        }
      } catch (_) {}
      throw StateError('Could not save playlists.');
    }
  }
}
