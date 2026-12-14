import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/core/providers.dart';

import 'helpers.dart';

void main() {
  group('Player Quality Preference', () {
    test('default quality is 0 and reads from preferences', () async {
      final container = await testContainer(values: {'player_max_height': 480});
      expect(container.read(playerQualityProvider), 480);
    });

    test('default quality is 0 when unset', () async {
      final container = await testContainer();
      expect(container.read(playerQualityProvider), 0);
    });

    test('select updates state and persists to preferences', () async {
      final prefs = await mockPreferences();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(playerQualityProvider), 0);

      container.read(playerQualityProvider.notifier).select(360);
      expect(container.read(playerQualityProvider), 360);
      expect(prefs.getInt('player_max_height'), 360);

      container.read(playerQualityProvider.notifier).select(-10);
      expect(container.read(playerQualityProvider), 0);
      expect(prefs.getInt('player_max_height'), 0);
    });
  });
}
