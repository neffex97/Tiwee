import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/main.dart';

import 'helpers.dart';

void main() {
  testWidgets('the app uses Figtree with a file for every weight it needs', (
    tester,
  ) async {
    final preferences = await mockPreferences();
    late ThemeData theme;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
        child: Consumer(
          builder: (context, ref, _) {
            final app = const TiweeApp().build(context, ref) as MaterialApp;
            theme = app.theme!;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(theme.textTheme.bodyMedium!.fontFamily, 'Figtree');
    expect(theme.textTheme.titleLarge!.fontFamily, 'Figtree');

    final manifest = await tester.runAsync(
      () => rootBundle.loadStructuredData(
        'FontManifest.json',
        (json) async => (jsonDecode(json) as List).cast<Map<String, dynamic>>(),
      ),
    );
    final figtree = manifest!.where((font) => font['family'] == 'Figtree');
    expect(figtree, hasLength(1));
    expect(
      [
        for (final file in figtree.single['fonts'] as List)
          (file as Map<String, dynamic>)['weight'],
      ],
      [300, 400, 500, 600, 700],
    );
  });

  test('the licences page names the font licence', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    registerFontLicense();

    final entries = await LicenseRegistry.licenses
        .where((entry) => entry.packages.contains('Figtree'))
        .toList();
    expect(entries, hasLength(1));
    expect(
      entries.single.paragraphs.map((p) => p.text).join(' '),
      contains('SIL Open Font License'),
    );
  });
}
