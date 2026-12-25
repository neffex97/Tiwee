import 'dart:async';

import 'package:better_player/better_player.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/core/utils/endless_stream.dart';
import 'package:tiwee/core/utils/stream_quality.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';

enum PaneStatus { loading, playing, buffering, failed }

const int _maxPaneHeight = 720;

/// How long a source has to play before it earns another restart.
const Duration _steadyAfter = Duration(seconds: 30);

/// How long a source may take to get ready. The player reports most dead
/// sources itself, but not one that ends before its first picture.
const Duration _readyWithin = Duration(seconds: 60);

/// The wait before a stream is opened. The player lets go of the one before it
/// in the background and does not say when, and a provider that allows two
/// streams would refuse a third.
const Duration streamClosingTime = Duration(milliseconds: 300);

/// The quality cap of one pane: the saved cap, never above 720p, since two
/// streams share the device and the connection. 0 (Auto) means 720p.
int paneQualityCap(int saved) =>
    saved <= 0 || saved > _maxPaneHeight ? _maxPaneHeight : saved;

/// The video of one Multi-Screen pane.
///
/// Tries each source of [channel] in turn, like the full screen player, and
/// draws nothing once all of them have failed: the pane around it says so.
class PaneVideo extends ConsumerStatefulWidget {
  const PaneVideo({
    required this.channel,
    required this.audible,
    required this.onStatus,
    super.key,
  });

  final ChannelEntity channel;

  /// Whether this pane is the one heard.
  final bool audible;

  /// Told when the pane starts playing, stalls, or runs out of sources. Never
  /// called during a build.
  final ValueChanged<PaneStatus> onStatus;

  @override
  ConsumerState<PaneVideo> createState() => _PaneVideoState();
}

class _PaneVideoState extends ConsumerState<PaneVideo>
    with WidgetsBindingObserver {
  late final List<StreamEntity> _streams;
  late final int _cap;
  late final List<int> _order;
  int _pos = 0;
  int _attempt = 0;
  BetterPlayerController? _controller;
  void Function(PlayerEvent)? _listener;

  /// Whether the current attempt is set up, and whether it has played.
  bool _ready = false;
  bool _started = false;

  /// Whether nothing covers the page, such as the channel picker.
  bool _uncovered = true;

  /// The current source has had its one restart.
  bool _restarted = false;
  Timer? _steady;
  bool _stalled = false;
  Timer? _overdue;
  Timer? _opening;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _streams = (widget.channel.streams ?? const <StreamEntity>[])
        .where((stream) => stream.url.isNotEmpty)
        .toList();
    _cap = paneQualityCap(ref.read(playerQualityProvider));
    _order = sourceOrder(_streams.length, startIndexForCap(_streams, _cap));
    if (_order.isEmpty) {
      _report(PaneStatus.failed);
    } else {
      _startSoon();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _uncovered = ModalRoute.isCurrentOf(context) ?? true;
    if (_uncovered && _ready && !_started) scheduleMicrotask(_play);
  }

  @override
  void didUpdateWidget(PaneVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.audible != widget.audible) _applyVolume();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _steady?.cancel();
    _overdue?.cancel();
    _opening?.cancel();
    _detach()?.call();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The player ignores play() while the app is not in front, and does not
    // remember it. Asked again once every observer has heard of the return.
    if (state == AppLifecycleState.resumed && _ready && !_started) {
      scheduleMicrotask(_play);
    }
  }

  void _report(PaneStatus status) {
    scheduleMicrotask(() {
      if (mounted) widget.onStatus(status);
    });
  }

  /// Lets go of the current player and returns what releases it.
  VoidCallback? _detach() {
    final controller = _controller;
    final listener = _listener;
    _controller = null;
    _listener = null;
    if (controller == null || listener == null) return null;
    return () => controller
      ..removeEventsListener(listener)
      ..dispose();
  }

  void _startSoon() {
    _opening = Timer(streamClosingTime, () {
      unawaited(_start());
      setState(() {});
    });
  }

  Future<void> _start() async {
    final attempt = _attempt;
    final stream = _streams[_order[_pos]];
    final controller = BetterPlayerController(
      PlayerConfiguration(
        // No auto play: volume and mixing are set first, so the silent pane
        // is never heard and neither pane takes the audio from the other.
        fit: BoxFit.contain,
        playerLogConfiguration: const PlayerLoggerConfiguration(
          logLevel: PlayerLogLevel.none,
        ),
        errorBuilder: (context, message) => const SizedBox.shrink(),
        controlsConfiguration: const PlayerControlsConfiguration(
          showControls: false,
        ),
      ),
    );
    void listener(PlayerEvent event) => _onEvent(attempt, event);
    controller.addEventsListener(listener);
    _controller = controller;
    _listener = listener;
    _overdue = Timer(_readyWithin, () => _fail(attempt));

    try {
      final headers = stream.headers;
      await controller.setupDataSource(
        PlayerDataSource(
          DataSourceType.network,
          stream.url,
          liveStream: true,
          overriddenDuration: endlessStreamDuration(stream.url),
          headers: headers.isEmpty ? null : headers,
        ),
      );
    } catch (error) {
      // Only the type: the message may carry the URL and its credentials.
      debugPrint(
        'Tiwee: pane source ${_pos + 1}/${_streams.length} failed: '
        '${error.runtimeType}',
      );
      _fail(attempt);
    }
  }

  void _onEvent(int attempt, PlayerEvent event) {
    if (attempt != _attempt || !mounted) return;
    switch (event.betterPlayerEventType) {
      // A live stream that ends would leave its last picture on screen.
      case PlayerEventType.exception || PlayerEventType.finished:
        _fail(attempt);
      case PlayerEventType.initialized:
        _ready = true;
        _overdue?.cancel();
        // Without mixing Android hands audio focus to one player and pauses
        // the other. It needs the data source, so this is the first chance.
        _controller?.setMixWithOthers(true);
        _applyVolume();
        _play();
      // Not on initialized: the player resets the track when setup completes.
      case PlayerEventType.metadataReady:
        _applyQuality();
      // Also sent while the stream is stalled, so it does not end a stall.
      case PlayerEventType.play:
        _started = true;
        _reportPlayback();
      case PlayerEventType.pause:
        _stopSteady();
      case PlayerEventType.bufferingStart when _started:
        _stalled = true;
        _reportPlayback();
      case PlayerEventType.bufferingEnd when _started:
        _stalled = false;
        _reportPlayback();
      default:
        break;
    }
  }

  void _reportPlayback() {
    if (_stalled) {
      _stopSteady();
      _report(PaneStatus.buffering);
    } else {
      _steady ??= Timer(_steadyAfter, () => _restarted = false);
      _report(PaneStatus.playing);
    }
  }

  void _stopSteady() {
    _steady?.cancel();
    _steady = null;
  }

  void _fail(int attempt) {
    if (!mounted || attempt != _attempt) return;
    _attempt++;
    // A source that was playing is likely to play again: a live stream paused
    // too long behind the picker, or a dropped connection.
    final again = _started && !_restarted;
    _ready = false;
    _started = false;
    _stalled = false;
    _stopSteady();
    _overdue?.cancel();
    // Disposing inside the controller's own event dispatch is not safe.
    final release = _detach();
    if (release != null) scheduleMicrotask(release);

    if (again) {
      _restarted = true;
    } else if (_pos + 1 < _order.length) {
      _pos++;
      _restarted = false;
    } else {
      _report(PaneStatus.failed);
      setState(() {});
      return;
    }
    _report(PaneStatus.loading);
    _startSoon();
    setState(() {});
  }

  /// Starts a player that is ready, unless the page is covered or the app is
  /// not in front: then it waits, as a pane that was already playing does. A
  /// player made in the background does not know that by itself.
  void _play() {
    final controller = _controller;
    if (!mounted || !_uncovered) return;
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) return;
    if (controller == null || !controller.isEngineReady) return;
    unawaited(controller.play());
  }

  void _applyVolume() {
    final controller = _controller;
    if (controller == null || !controller.isEngineReady) return;
    unawaited(controller.setVolume(widget.audible ? 1 : 0));
  }

  void _applyQuality() {
    final controller = _controller;
    if (controller == null || !controller.isEngineReady) return;
    try {
      final tracks = controller.betterPlayerAsmsTracks;
      final height = targetHeight(
        trackHeights(tracks.map((track) => track.height)),
        _cap,
      );
      if (height == null) return;
      final best = tracks
          .where((track) => track.height == height)
          .reduce((a, b) => (b.bitrate ?? 0) > (a.bitrate ?? 0) ? b : a);
      controller.setTrack(best);
    } catch (_) {
      // Quality is a preference; a player that refuses it still plays.
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) return const SizedBox.shrink();
    return BetterPlayer(key: ValueKey(_attempt), controller: controller);
  }
}
