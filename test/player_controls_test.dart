import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiwee/presentation/screens/home/player_controls.dart';

import 'helpers.dart';

void main() {
  group('follows the design:', _designTests);

  testWidgets(
    'renders title, Live, source info and sources button appropriately',
    (tester) async {
      // sourceCount: 3
      await pumpApp(
        tester,
        PlayerControls(
          title: 'News Channel',
          visible: true,
          playing: true,
          buffering: false,
          muted: false,
          fullScreen: false,
          sourceIndex: 1,
          sourceCount: 3,
          canRetry: false,
          qualityChoices: const [0, 720, 480],
          selectedQuality: 0,
          onSelectQuality: (_) {},
          sourceQualities: const [],
          onBack: () {},
          onTogglePlay: () {},
          onToggleMute: () {},
          onToggleFullScreen: () {},
          onSelectSource: (_) {},
          onInteraction: () {},
          onSourcePickerChanged: (_) {},
          playFocusNode: FocusNode(),
        ),
      );

      expect(find.text('News Channel'), findsOneWidget);
      expect(find.text('Live'), findsOneWidget);
      expect(find.text('Source 2 of 3'), findsOneWidget);
      expect(find.byKey(const Key('player-sources')), findsOneWidget);

      // sourceCount: 1, canRetry: false
      await pumpApp(
        tester,
        PlayerControls(
          title: 'Channel One',
          visible: true,
          playing: true,
          buffering: false,
          muted: false,
          fullScreen: false,
          sourceIndex: 0,
          sourceCount: 1,
          canRetry: false,
          qualityChoices: const [0, 720],
          selectedQuality: 0,
          onSelectQuality: (_) {},
          sourceQualities: const [],
          onBack: () {},
          onTogglePlay: () {},
          onToggleMute: () {},
          onToggleFullScreen: () {},
          onSelectSource: (_) {},
          onInteraction: () {},
          onSourcePickerChanged: (_) {},
          playFocusNode: FocusNode(),
        ),
      );
      expect(find.text('Channel One'), findsOneWidget);
      expect(find.textContaining('Source'), findsNothing);
      expect(find.byKey(const Key('player-sources')), findsOneWidget);

      // sourceCount: 1, canRetry: true
      await pumpApp(
        tester,
        PlayerControls(
          title: 'Retry Channel',
          visible: true,
          playing: true,
          buffering: false,
          muted: false,
          fullScreen: false,
          sourceIndex: 0,
          sourceCount: 1,
          canRetry: true,
          qualityChoices: const [0],
          selectedQuality: 0,
          onSelectQuality: (_) {},
          sourceQualities: const [],
          onBack: () {},
          onTogglePlay: () {},
          onToggleMute: () {},
          onToggleFullScreen: () {},
          onSelectSource: (_) {},
          onInteraction: () {},
          onSourcePickerChanged: (_) {},
          playFocusNode: FocusNode(),
        ),
      );
      expect(find.text('Retry Channel'), findsOneWidget);
      expect(find.textContaining('Source'), findsNothing);
      expect(find.byKey(const Key('player-sources')), findsOneWidget);
    },
  );

  testWidgets(
    'tapping play, mute, and back calls respective callbacks and switches icons',
    (tester) async {
      var playTapped = false;
      var muteTapped = false;
      var backTapped = false;

      await pumpApp(
        tester,
        PlayerControls(
          title: 'Test',
          visible: true,
          playing: true,
          buffering: false,
          muted: false,
          fullScreen: false,
          sourceIndex: 0,
          sourceCount: 2,
          canRetry: false,
          qualityChoices: const [0],
          selectedQuality: 0,
          onSelectQuality: (_) {},
          sourceQualities: const [],
          onBack: () => backTapped = true,
          onTogglePlay: () => playTapped = true,
          onToggleMute: () => muteTapped = true,
          onToggleFullScreen: () {},
          onSelectSource: (_) {},
          onInteraction: () {},
          onSourcePickerChanged: (_) {},
          playFocusNode: FocusNode(),
        ),
      );

      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
      expect(find.byIcon(Icons.volume_up_outlined), findsOneWidget);

      await tester.tap(find.byKey(const Key('player-play-pause')));
      expect(playTapped, isTrue);

      await tester.tap(find.byKey(const Key('player-mute')));
      expect(muteTapped, isTrue);

      await tester.tap(find.byKey(const Key('player-back')));
      expect(backTapped, isTrue);

      // Test muted and paused icons
      await pumpApp(
        tester,
        PlayerControls(
          title: 'Test',
          visible: true,
          playing: false,
          buffering: false,
          muted: true,
          fullScreen: false,
          sourceIndex: 0,
          sourceCount: 2,
          canRetry: false,
          qualityChoices: const [0],
          selectedQuality: 0,
          onSelectQuality: (_) {},
          sourceQualities: const [],
          onBack: () {},
          onTogglePlay: () {},
          onToggleMute: () {},
          onToggleFullScreen: () {},
          onSelectSource: (_) {},
          onInteraction: () {},
          onSourcePickerChanged: (_) {},
          playFocusNode: FocusNode(),
        ),
      );

      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
      expect(find.byIcon(Icons.volume_off_outlined), findsOneWidget);
    },
  );

  testWidgets(
    'sources sheet: tap sources button, select Source 3 calls onSelectSource(2) and closes sheet',
    (tester) async {
      int? selectedIndex;
      final pickerStateChanges = <bool>[];

      await pumpApp(
        tester,
        PlayerControls(
          title: 'Test',
          visible: true,
          playing: true,
          buffering: false,
          muted: false,
          fullScreen: false,
          sourceIndex: 0,
          sourceCount: 3,
          canRetry: false,
          qualityChoices: const [0, 720],
          selectedQuality: 0,
          onSelectQuality: (_) {},
          sourceQualities: const [],
          onBack: () {},
          onTogglePlay: () {},
          onToggleMute: () {},
          onToggleFullScreen: () {},
          onSelectSource: (i) => selectedIndex = i,
          onInteraction: () {},
          onSourcePickerChanged: (open) => pickerStateChanges.add(open),
          playFocusNode: FocusNode(),
        ),
      );

      await tester.tap(find.byKey(const Key('player-sources')));
      await tester.pumpAndSettle();

      expect(pickerStateChanges, [true]);
      expect(find.text('Source 3'), findsOneWidget);

      await tester.tap(find.text('Source 3'));
      await tester.pumpAndSettle();

      expect(selectedIndex, 2);
      expect(find.text('Source 3'), findsNothing);
      expect(pickerStateChanges, [true, false]);
    },
  );

  testWidgets('visible: false ignores taps and opacity is 0', (tester) async {
    var interactionCalled = false;
    var backTapped = false;

    await pumpApp(
      tester,
      PlayerControls(
        title: 'Test',
        visible: false,
        playing: true,
        buffering: false,
        muted: false,
        fullScreen: false,
        sourceIndex: 0,
        sourceCount: 1,
        canRetry: false,
        qualityChoices: const [0],
        selectedQuality: 0,
        onSelectQuality: (_) {},
        sourceQualities: const [],
        onBack: () => backTapped = true,
        onTogglePlay: () {},
        onToggleMute: () {},
        onToggleFullScreen: () {},
        onSelectSource: (_) {},
        onInteraction: () => interactionCalled = true,
        onSourcePickerChanged: (_) {},
        playFocusNode: FocusNode(),
      ),
    );

    final opacityWidget = tester.widget<AnimatedOpacity>(
      find.byType(AnimatedOpacity),
    );
    expect(opacityWidget.opacity, 0.0);

    await tester.tap(find.byKey(const Key('player-back')), warnIfMissed: false);
    expect(backTapped, isFalse);
    expect(interactionCalled, isFalse);
  });

  for (final size in [const Size(568, 320), const Size(360, 800)]) {
    testWidgets('no overflow at $size with text scale 2', (tester) async {
      setViewSize(tester, size);
      await pumpApp(
        tester,
        wrapInScaffold: false,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: Scaffold(
              body: PlayerControls(
                title: 'A Very Long Channel Name That Might Overflow',
                visible: true,
                playing: true,
                buffering: false,
                muted: false,
                fullScreen: false,
                sourceIndex: 1,
                sourceCount: 3,
                canRetry: true,
                qualityChoices: const [0, 720, 480],
                selectedQuality: 0,
                onSelectQuality: (_) {},
                sourceQualities: const ['720p', '480p', '360p'],
                onBack: () {},
                onTogglePlay: () {},
                onToggleMute: () {},
                onToggleFullScreen: () {},
                onSelectSource: (_) {},
                onInteraction: () {},
                onSourcePickerChanged: (_) {},
                playFocusNode: FocusNode(),
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'keyboard navigation: enter and arrowRight work with play and mute',
    (tester) async {
      var playTapped = false;
      var muteTapped = false;
      final playFocus = FocusNode();
      addTearDown(playFocus.dispose);

      await pumpApp(
        tester,
        PlayerControls(
          title: 'Test',
          visible: true,
          playing: true,
          buffering: false,
          muted: false,
          fullScreen: false,
          sourceIndex: 0,
          sourceCount: 1,
          canRetry: false,
          qualityChoices: const [0],
          selectedQuality: 0,
          onSelectQuality: (_) {},
          sourceQualities: const [],
          onBack: () {},
          onTogglePlay: () => playTapped = true,
          onToggleMute: () => muteTapped = true,
          onToggleFullScreen: () {},
          onSelectSource: (_) {},
          onInteraction: () {},
          onSourcePickerChanged: (_) {},
          playFocusNode: playFocus,
        ),
      );

      playFocus.requestFocus();
      await tester.pump();
      expect(playFocus.hasFocus, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(playTapped, isTrue);

      // Arrow right moves focus to mute button
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(muteTapped, isTrue);
    },
  );

  testWidgets(
    'keyboard navigation with select key and D-pad in sources sheet',
    (tester) async {
      var playTapped = false;
      var muteTapped = false;
      int? selectedSource;
      final playFocus = FocusNode();
      addTearDown(playFocus.dispose);

      await pumpApp(
        tester,
        PlayerControls(
          title: 'Test',
          visible: true,
          playing: true,
          buffering: false,
          muted: false,
          fullScreen: false,
          sourceIndex: 0,
          sourceCount: 3,
          canRetry: false,
          qualityChoices: const [0, 720],
          selectedQuality: 0,
          onSelectQuality: (_) {},
          sourceQualities: const [],
          onBack: () {},
          onTogglePlay: () => playTapped = true,
          onToggleMute: () => muteTapped = true,
          onToggleFullScreen: () {},
          onSelectSource: (i) => selectedSource = i,
          onInteraction: () {},
          onSourcePickerChanged: (_) {},
          playFocusNode: playFocus,
        ),
      );

      playFocus.requestFocus();
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(playTapped, isTrue);

      // Focus order: play -> prev source -> next source -> mute.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(muteTapped, isTrue);

      // Open sources sheet via tap
      await tester.tap(find.byKey(const Key('player-sources')));
      await tester.pumpAndSettle();

      expect(find.text('Source 1'), findsOneWidget);
      expect(find.text('Source 2'), findsOneWidget);

      // Focus starts on the selected quality tile (Auto). Down through the
      // other qualities (720p, 480p, 360p, 240p are not all listed here: only
      // Auto and 720p), then Source 1 and Source 2: Select picks Source 2.
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();

      expect(selectedSource, 1);
      expect(find.text('Source 2'), findsNothing, reason: 'sheet closed');
    },
  );

  testWidgets(
    'pointer down on visible control calls onInteraction, hidden does not',
    (tester) async {
      var interactionCount = 0;

      await pumpApp(
        tester,
        PlayerControls(
          title: 'Test',
          visible: true,
          playing: true,
          buffering: false,
          muted: false,
          fullScreen: false,
          sourceIndex: 0,
          sourceCount: 1,
          canRetry: false,
          qualityChoices: const [0],
          selectedQuality: 0,
          onSelectQuality: (_) {},
          sourceQualities: const [],
          onBack: () {},
          onTogglePlay: () {},
          onToggleMute: () {},
          onToggleFullScreen: () {},
          onSelectSource: (_) {},
          onInteraction: () => interactionCount++,
          onSourcePickerChanged: (_) {},
          playFocusNode: FocusNode(),
        ),
      );

      await tester.tap(find.byKey(const Key('player-back')));
      expect(interactionCount, 1);

      // Now test with visible: false
      interactionCount = 0;
      await pumpApp(
        tester,
        PlayerControls(
          title: 'Test',
          visible: false,
          playing: true,
          buffering: false,
          muted: false,
          fullScreen: false,
          sourceIndex: 0,
          sourceCount: 1,
          canRetry: false,
          qualityChoices: const [0],
          selectedQuality: 0,
          onSelectQuality: (_) {},
          sourceQualities: const [],
          onBack: () {},
          onTogglePlay: () {},
          onToggleMute: () {},
          onToggleFullScreen: () {},
          onSelectSource: (_) {},
          onInteraction: () => interactionCount++,
          onSourcePickerChanged: (_) {},
          playFocusNode: FocusNode(),
        ),
      );

      await tester.tap(
        find.byKey(const Key('player-back')),
        warnIfMissed: false,
      );
      expect(interactionCount, 0);
    },
  );

  testWidgets('info button opens sheet with title, Live and source info', (
    tester,
  ) async {
    final pickerStateChanges = <bool>[];

    await pumpApp(
      tester,
      PlayerControls(
        title: 'News Channel',
        visible: true,
        playing: true,
        buffering: false,
        muted: false,
        fullScreen: false,
        sourceIndex: 1,
        sourceCount: 3,
        canRetry: false,
        qualityChoices: const [0],
        selectedQuality: 0,
        onSelectQuality: (_) {},
        sourceQualities: const [],
        onBack: () {},
        onTogglePlay: () {},
        onToggleMute: () {},
        onToggleFullScreen: () {},
        onSelectSource: (_) {},
        onInteraction: () {},
        onSourcePickerChanged: (open) => pickerStateChanges.add(open),
        playFocusNode: FocusNode(),
      ),
    );

    expect(find.byKey(const Key('player-info')), findsOneWidget);

    await tester.tap(find.byKey(const Key('player-info')));
    await tester.pumpAndSettle();

    expect(find.text('News Channel'), findsWidgets);
    expect(find.text('Live'), findsWidgets);
    expect(find.text('Source 2 of 3'), findsWidgets);
    expect(pickerStateChanges, isEmpty);

    // Dismiss the sheet before the next pump.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Single source: no source line, but info button still shown.
    await pumpApp(
      tester,
      PlayerControls(
        title: 'Solo Channel',
        visible: true,
        playing: true,
        buffering: false,
        muted: false,
        fullScreen: false,
        sourceIndex: 0,
        sourceCount: 1,
        canRetry: false,
        qualityChoices: const [0],
        selectedQuality: 0,
        onSelectQuality: (_) {},
        sourceQualities: const [],
        onBack: () {},
        onTogglePlay: () {},
        onToggleMute: () {},
        onToggleFullScreen: () {},
        onSelectSource: (_) {},
        onInteraction: () {},
        onSourcePickerChanged: (_) {},
        playFocusNode: FocusNode(),
      ),
    );

    expect(find.byKey(const Key('player-info')), findsOneWidget);

    await tester.tap(find.byKey(const Key('player-info')));
    await tester.pumpAndSettle();

    expect(find.text('Solo Channel'), findsWidgets);
    expect(find.text('Live'), findsWidgets);
    expect(find.textContaining('Source'), findsNothing);
  });

  testWidgets(
    'prev/next source buttons wrap around; absent with a single source',
    (tester) async {
      int? selected;

      await pumpApp(
        tester,
        PlayerControls(
          title: 'Test',
          visible: true,
          playing: true,
          buffering: false,
          muted: false,
          fullScreen: false,
          sourceIndex: 0,
          sourceCount: 3,
          canRetry: false,
          qualityChoices: const [0],
          selectedQuality: 0,
          onSelectQuality: (_) {},
          sourceQualities: const [],
          onBack: () {},
          onTogglePlay: () {},
          onToggleMute: () {},
          onToggleFullScreen: () {},
          onSelectSource: (i) => selected = i,
          onInteraction: () {},
          onSourcePickerChanged: (_) {},
          playFocusNode: FocusNode(),
        ),
      );

      expect(find.byKey(const Key('player-prev-source')), findsOneWidget);
      expect(find.byKey(const Key('player-next-source')), findsOneWidget);

      await tester.tap(find.byKey(const Key('player-next-source')));
      expect(selected, 1);

      selected = null;
      await tester.tap(find.byKey(const Key('player-prev-source')));
      expect(selected, 2);

      // Single source: neither button exists.
      await pumpApp(
        tester,
        PlayerControls(
          title: 'Test',
          visible: true,
          playing: true,
          buffering: false,
          muted: false,
          fullScreen: false,
          sourceIndex: 0,
          sourceCount: 1,
          canRetry: false,
          qualityChoices: const [0],
          selectedQuality: 0,
          onSelectQuality: (_) {},
          sourceQualities: const [],
          onBack: () {},
          onTogglePlay: () {},
          onToggleMute: () {},
          onToggleFullScreen: () {},
          onSelectSource: (_) {},
          onInteraction: () {},
          onSourcePickerChanged: (_) {},
          playFocusNode: FocusNode(),
        ),
      );

      expect(find.byKey(const Key('player-prev-source')), findsNothing);
      expect(find.byKey(const Key('player-next-source')), findsNothing);
    },
  );

  testWidgets('at width 360 prev/next are absent but sources remains', (
    tester,
  ) async {
    setViewSize(tester, const Size(360, 800));

    await pumpApp(
      tester,
      PlayerControls(
        title: 'Test',
        visible: true,
        playing: true,
        buffering: false,
        muted: false,
        fullScreen: false,
        sourceIndex: 0,
        sourceCount: 3,
        canRetry: false,
        qualityChoices: const [0],
        selectedQuality: 0,
        onSelectQuality: (_) {},
        sourceQualities: const [],
        onBack: () {},
        onTogglePlay: () {},
        onToggleMute: () {},
        onToggleFullScreen: () {},
        onSelectSource: (_) {},
        onInteraction: () {},
        onSourcePickerChanged: (_) {},
        playFocusNode: FocusNode(),
      ),
    );

    expect(find.byKey(const Key('player-prev-source')), findsNothing);
    expect(find.byKey(const Key('player-next-source')), findsNothing);
    expect(find.byKey(const Key('player-sources')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'gear sheet at sourceCount 1 shows Quality, Auto, 720p, and no Source header',
    (tester) async {
      await pumpApp(
        tester,
        PlayerControls(
          title: 'Test',
          visible: true,
          playing: true,
          buffering: false,
          muted: false,
          fullScreen: false,
          sourceIndex: 0,
          sourceCount: 1,
          canRetry: false,
          qualityChoices: const [0, 720],
          selectedQuality: 0,
          onSelectQuality: (_) {},
          sourceQualities: const [],
          onBack: () {},
          onTogglePlay: () {},
          onToggleMute: () {},
          onToggleFullScreen: () {},
          onSelectSource: (_) {},
          onInteraction: () {},
          onSourcePickerChanged: (_) {},
          playFocusNode: FocusNode(),
        ),
      );

      await tester.tap(find.byKey(const Key('player-sources')));
      await tester.pumpAndSettle();

      expect(find.text('Quality'), findsOneWidget);
      expect(find.text('Auto'), findsOneWidget);
      expect(find.text('720p'), findsOneWidget);
      expect(find.text('Source'), findsNothing);
    },
  );

  testWidgets('tapping 480p calls onSelectQuality(480) and closes sheet', (
    tester,
  ) async {
    int? selectedQuality;

    await pumpApp(
      tester,
      PlayerControls(
        title: 'Test',
        visible: true,
        playing: true,
        buffering: false,
        muted: false,
        fullScreen: false,
        sourceIndex: 0,
        sourceCount: 1,
        canRetry: false,
        qualityChoices: const [0, 720, 480],
        selectedQuality: 0,
        onSelectQuality: (h) => selectedQuality = h,
        sourceQualities: const [],
        onBack: () {},
        onTogglePlay: () {},
        onToggleMute: () {},
        onToggleFullScreen: () {},
        onSelectSource: (_) {},
        onInteraction: () {},
        onSourcePickerChanged: (_) {},
        playFocusNode: FocusNode(),
      ),
    );

    await tester.tap(find.byKey(const Key('player-sources')));
    await tester.pumpAndSettle();

    expect(find.text('480p'), findsOneWidget);
    await tester.tap(find.text('480p'));
    await tester.pumpAndSettle();

    expect(selectedQuality, 480);
    expect(find.text('480p'), findsNothing);
  });

  testWidgets(
    'with sourceCount 2 and sourceQualities [720p, 480p] the tiles show those subtitles',
    (tester) async {
      await pumpApp(
        tester,
        PlayerControls(
          title: 'Test',
          visible: true,
          playing: true,
          buffering: false,
          muted: false,
          fullScreen: false,
          sourceIndex: 0,
          sourceCount: 2,
          canRetry: false,
          qualityChoices: const [0, 720],
          selectedQuality: 0,
          onSelectQuality: (_) {},
          sourceQualities: const ['720p', '480p'],
          onBack: () {},
          onTogglePlay: () {},
          onToggleMute: () {},
          onToggleFullScreen: () {},
          onSelectSource: (_) {},
          onInteraction: () {},
          onSourcePickerChanged: (_) {},
          playFocusNode: FocusNode(),
        ),
      );

      await tester.tap(find.byKey(const Key('player-sources')));
      await tester.pumpAndSettle();

      expect(find.text('720p'), findsWidgets);
      expect(find.text('480p'), findsOneWidget);
    },
  );
}

/// The measures come from the player of the IPTVify design.
void _designTests() {
  Future<void> pump(WidgetTester tester, {EdgeInsets notch = EdgeInsets.zero}) {
    setViewSize(tester, const Size(812, 375));
    return pumpApp(
      tester,
      wrapInScaffold: false,
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(padding: notch),
          child: Scaffold(
            body: PlayerControls(
              title: 'News Channel',
              visible: true,
              playing: true,
              buffering: false,
              muted: false,
              fullScreen: false,
              sourceIndex: 0,
              sourceCount: 3,
              canRetry: false,
              qualityChoices: const [0],
              selectedQuality: 0,
              onSelectQuality: (_) {},
              sourceQualities: const [],
              onBack: () {},
              onTogglePlay: () {},
              onToggleMute: () {},
              onToggleFullScreen: () {},
              onSelectSource: (_) {},
              onInteraction: () {},
              onSourcePickerChanged: (_) {},
              playFocusNode: FocusNode(),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('the bottom bar is a wide pill close to the screen edges', (
    tester,
  ) async {
    await pump(tester);

    expect(
      tester.getRect(find.byKey(const Key('player-bar'))),
      const Rect.fromLTRB(12, 295, 800, 363),
    );
  });

  testWidgets('the buttons of the bar are evenly spaced and easy to hit', (
    tester,
  ) async {
    await pump(tester);

    final buttons = [
      for (final key in const [
        'player-play-pause',
        'player-prev-source',
        'player-next-source',
        'player-mute',
      ])
        tester.getRect(find.byKey(Key(key))),
    ];
    for (final rect in buttons) {
      expect(rect.size, const Size.square(44));
    }
    final gaps = [
      for (var i = 1; i < buttons.length; i++)
        buttons[i].center.dx - buttons[i - 1].center.dx,
    ];
    expect(gaps.toSet(), hasLength(1));
  });

  testWidgets('the controls stay clear of the notch', (tester) async {
    await pump(
      tester,
      notch: const EdgeInsets.only(left: 62, right: 62, bottom: 21),
    );

    expect(
      tester.getRect(find.byKey(const Key('player-bar'))),
      const Rect.fromLTRB(62, 286, 750, 354),
    );
    expect(
      tester.getRect(find.byKey(const Key('player-back'))).left,
      greaterThanOrEqualTo(62),
    );
  });

  testWidgets('only a remote or keyboard shows which button has the focus', (
    tester,
  ) async {
    addTearDown(
      () => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic,
    );
    ShapeBorder? shapeOfInfo() => tester
        .widget<Material>(
          find.descendant(
            of: find.byKey(const Key('player-info')),
            matching: find.byType(Material),
          ),
        )
        .shape;
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTouch;
    await pump(tester);
    Focus.of(
      tester.element(
        find.descendant(
          of: find.byKey(const Key('player-info')),
          matching: find.byType(Icon),
        ),
      ),
    ).requestFocus();
    await tester.pump();
    expect(shapeOfInfo(), const CircleBorder());

    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    await tester.pump();
    expect(shapeOfInfo(), isNot(const CircleBorder()));
  });
}
