import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/consts.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/core/utils/sleep_timer.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/presentation/screens/multi_screen/channel_picker.dart';
import 'package:tiwee/presentation/screens/multi_screen/pane_video.dart';
import 'package:tiwee/presentation/widgets/channel_player.dart';
import 'package:tiwee/presentation/widgets/focusable_tile.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

class _Pane {
  ChannelEntity? channel;
  PaneStatus status = PaneStatus.loading;

  /// Changes whenever the pane needs a new player.
  int generation = 0;

  bool get isPlaying =>
      channel != null &&
      (status == PaneStatus.playing || status == PaneStatus.buffering);

  bool get hasFailed => channel != null && status == PaneStatus.failed;
}

/// Two live channels side by side, or stacked in portrait. Only the selected
/// pane is heard.
///
/// Never holds more than two streams: the panes are taken down while one of
/// their channels plays full screen.
class MultiScreenPage extends ConsumerStatefulWidget {
  const MultiScreenPage({super.key});

  @override
  ConsumerState<MultiScreenPage> createState() => _MultiScreenPageState();
}

class _MultiScreenPageState extends ConsumerState<MultiScreenPage> {
  final List<_Pane> _panes = [_Pane(), _Pane()];
  int _selected = 0;
  int _generation = 0;

  /// The players are down: full screen is open, or the page is closing.
  bool _suspended = false;

  /// A picker or the full screen player is on its way up or open.
  bool _busy = false;
  bool _fullScreen = false;
  bool _expired = false;
  late final ProviderSubscription<int> _sleepTimer;

  @override
  void initState() {
    super.initState();
    // Not ref.listen: Riverpod pauses that while this route is covered, and
    // the timer may run out with the picker or full screen on top.
    _sleepTimer = ProviderScope.containerOf(
      context,
      listen: false,
    ).listen<int>(sleepTimerExpiredProvider, (_, _) => _onSleepExpired());
    _keepAwake(true);
  }

  @override
  void dispose() {
    _sleepTimer.close();
    _keepAwake(false);
    super.dispose();
  }

  /// Keeping the screen on is a comfort: without the plugin, carry on.
  void _keepAwake(bool on) {
    unawaited(
      (on ? WakelockPlus.enable() : WakelockPlus.disable()).catchError((_) {}),
    );
  }

  void _onSleepExpired() {
    if (_expired || !mounted) return;
    _expired = true;
    // The full screen player closes itself and says why; this page follows
    // once it has.
    if (_fullScreen) return;
    final route = ModalRoute.of(context);
    // Already closing: popping up to it would empty the whole app.
    if (route == null || !route.isActive) return;
    Navigator.of(context).popUntil((other) => other == route);
    _closeForSleep(announce: true);
  }

  void _closeForSleep({required bool announce}) {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _suspended = true);
    Navigator.of(context).pop();
    if (announce) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Sleep timer ended playback')),
      );
    }
  }

  void _onPaneTap(int index) {
    if (_panes[index].channel == null) {
      unawaited(_choose(index));
    } else if (_panes[index].hasFailed) {
      _retry(index);
    } else if (_selected != index) {
      setState(() => _selected = index);
    } else {
      unawaited(_openFullScreen(index));
    }
  }

  Future<void> _choose(int index) async {
    if (_busy) return;
    _busy = true;
    final channel = await showChannelPicker(context);
    _busy = false;
    if (channel == null || !mounted || _expired) return;
    ref.read(recentChannelIdsProvider.notifier).add(channel.id);
    setState(() {
      _panes[index]
        ..channel = channel
        ..status = PaneStatus.loading
        ..generation = ++_generation;
      _selected = index;
    });
  }

  void _onStatus(int index, PaneStatus status) {
    setState(() {
      _panes[index].status = status;
      // A pane that failed has nothing to hear, so it gives up the sound.
      final other = 1 - _selected;
      if (_panes[_selected].hasFailed && _panes[other].isPlaying) {
        _selected = other;
      }
    });
  }

  void _close(int index) {
    final other = 1 - index;
    setState(() {
      _panes[index].channel = null;
      if (_selected == index && _panes[other].channel != null) {
        _selected = other;
      }
    });
  }

  void _retry(int index) {
    setState(() {
      _panes[index]
        ..status = PaneStatus.loading
        ..generation = ++_generation;
    });
  }

  Future<void> _openFullScreen(int index) async {
    final channel = _panes[index].channel;
    if (_busy || channel == null) return;
    _busy = true;
    setState(() => _suspended = true);
    // The pane players must be gone before the full screen one connects.
    await WidgetsBinding.instance.endOfFrame;
    await Future<void>.delayed(streamClosingTime);
    if (!mounted || _expired) return;
    // Back was pressed meanwhile, and the page is on its way out.
    if (ModalRoute.of(context)?.isCurrent == false) return;
    _fullScreen = true;
    await launchChannelPlayer(context, channel);
    // And the full screen one gone before the panes reconnect.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    _fullScreen = false;
    _busy = false;
    if (_expired) {
      _closeForSleep(announce: false);
      return;
    }
    _keepAwake(true);
    setState(() {
      _suspended = false;
      for (final pane in _panes) {
        pane.status = PaneStatus.loading;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    key: const Key('multi-back'),
                    tooltip: 'Back',
                    color: Colors.white,
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const Padding(
                    padding: EdgeInsets.only(right: 12),
                    child: Text(
                      'Multi-Screen',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  // One Flex for both orientations, so turning the device
                  // keeps the players.
                  child: Flex(
                    direction: constraints.maxWidth > constraints.maxHeight
                        ? Axis.horizontal
                        : Axis.vertical,
                    spacing: 8,
                    children: [
                      for (var i = 0; i < _panes.length; i++)
                        Expanded(key: ValueKey(i), child: _pane(i)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pane(int index) {
    final pane = _panes[index];
    final channel = pane.channel;
    final selected = _selected == index && channel != null;

    return DecoratedBox(
      key: Key('multi-pane-$index'),
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: selected ? kPurple : Colors.white12,
          width: 2,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Column(
          children: [
            // Above the video rather than on it, so that a remote can move
            // from the video up to these buttons.
            if (channel != null)
              SizedBox(height: 40, child: _paneHeader(index, channel)),
            Expanded(key: const ValueKey('body'), child: _paneBody(index)),
          ],
        ),
      ),
    );
  }

  Widget _paneHeader(int index, ChannelEntity channel) => Row(
    children: [
      const SizedBox(width: 8),
      if (_selected == index) ...[
        const Icon(Icons.volume_up, size: 16, color: Colors.white70),
        const SizedBox(width: 6),
      ],
      Expanded(
        child: Text(
          channel.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white),
        ),
      ),
      IconButton(
        key: Key('multi-pane-swap-$index'),
        tooltip: 'Change channel',
        iconSize: 20,
        color: Colors.white,
        visualDensity: VisualDensity.compact,
        onPressed: () => unawaited(_choose(index)),
        icon: const Icon(Icons.swap_horiz),
      ),
      IconButton(
        key: Key('multi-pane-close-$index'),
        tooltip: 'Close',
        iconSize: 20,
        color: Colors.white,
        visualDensity: VisualDensity.compact,
        onPressed: () => _close(index),
        icon: const Icon(Icons.close),
      ),
    ],
  );

  Widget _paneBody(int index) {
    final pane = _panes[index];
    final channel = pane.channel;
    final waiting =
        pane.status == PaneStatus.loading ||
        pane.status == PaneStatus.buffering;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (channel != null && !_suspended)
          // On iOS the video is a native view that claims touches, so it takes
          // none and the tile above it gets them all.
          ExcludeFocus(
            child: IgnorePointer(
              child: PaneVideo(
                key: ValueKey(pane.generation),
                channel: channel,
                audible: _selected == index,
                onStatus: (status) => _onStatus(index, status),
              ),
            ),
          ),
        if (channel != null && !_suspended && waiting)
          const IgnorePointer(
            child: Center(child: CircularProgressIndicator()),
          ),
        // One tile for every state, so that a remote keeps its place when the
        // pane fails or starts again.
        FocusableTile(
          key: const ValueKey('tile'),
          autofocus: index == 0,
          borderRadius: 12,
          semanticLabel: channel == null
              ? 'Choose channel'
              : pane.hasFailed
              ? '${channel.name}, ${_failureText(index)} Retry'
              : channel.name,
          onTap: () => _onPaneTap(index),
          child: channel == null
              ? _empty(index)
              : pane.hasFailed
              ? _failure(index)
              : const ColoredBox(color: Colors.transparent),
        ),
      ],
    );
  }

  Widget _empty(int index) => ColoredBox(
    key: Key('multi-pane-add-$index'),
    color: Colors.transparent,
    child: const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          Icon(Icons.add, size: 40, color: Colors.white70),
          Text('Choose channel', style: TextStyle(color: Colors.white70)),
        ],
      ),
    ),
  );

  String _failureText(int index) => _panes[1 - index].isPlaying
      ? 'This channel could not be played. Your provider may allow only one '
            'stream at a time.'
      : 'This channel could not be played.';

  /// Looks like a message with a button, but the whole pane is the button.
  Widget _failure(int index) => ColoredBox(
    color: Colors.transparent,
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Text(
              _failureText(index),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
            DecoratedBox(
              key: Key('multi-pane-retry-$index'),
              decoration: BoxDecoration(
                color: kPurple,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                child: Text('Retry', style: TextStyle(color: Colors.white)),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
