import 'dart:async';

import 'package:better_player/better_player.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/utils/sleep_timer.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/gen/assets.gen.dart';

/// Full screen player for a channel.
///
/// Public IPTV sources go offline constantly, so the player receives every
/// stream the channel has (best quality first) and falls through to the next
/// one when a source fails, instead of leaving the user on a spinner.
class Player extends ConsumerStatefulWidget {
  const Player({required this.title, required this.streams, super.key});

  final String title;
  final List<StreamEntity> streams;

  @override
  ConsumerState<Player> createState() => _PlayerState();
}

class _PlayerState extends ConsumerState<Player> {
  late BetterPlayerController _controller;
  late void Function(PlayerEvent) _controllerListener;
  int _attempt = 0;
  bool _exhausted = false;
  bool _inInitState = false;

  @override
  void initState() {
    super.initState();
    _inInitState = true;
    unawaited(_startAttempt(0));
    _inInitState = false;
  }

  PlayerConfiguration _configuration() {
    return PlayerConfiguration(
      autoPlay: true,
      fit: BoxFit.contain,
      allowedScreenSleep: false,
      autoDetectFullscreenDeviceOrientation: true,
      playerLogConfiguration: const PlayerLoggerConfiguration(
        logLevel: PlayerLogLevel.none,
      ),
      errorBuilder: (context, message) =>
          _PlaybackMessage(title: widget.title, message: message),
      controlsConfiguration: PlayerControlsConfiguration(
        // Live TV has no timeline to scrub or duration to show.
        enableProgressBar: false,
        enableProgressText: false,
        enableSkips: false,
        enablePlaybackSpeed: false,
        loadingWidget: SizedBox(
          width: 100,
          child: Assets.animation.spinner.lottie(
            width: 60,
            repeat: true,
            reverse: true,
          ),
        ),
      ),
    );
  }

  Future<void> _startAttempt(int sourceIndex) async {
    final attempt = _attempt;
    void listener(PlayerEvent event) => _onPlayerEvent(attempt, event);
    final controller = BetterPlayerController(_configuration())
      ..addEventsListener(listener);
    _controller = controller;
    _controllerListener = listener;

    try {
      await controller.setupDataSource(_dataSourceAt(sourceIndex));
    } catch (error) {
      debugPrint(
        'Tiwee: source setup failed for ${widget.title} '
        '(attempt ${sourceIndex + 1}/${widget.streams.length}): '
        '${error.runtimeType}',
      );
      _handleAttemptFailure(attempt);
    }
  }

  PlayerDataSource _dataSourceAt(int index) {
    final stream = widget.streams[index];
    final headers = stream.headers;

    return PlayerDataSource(
      DataSourceType.network,
      stream.url,
      // Marking the source as live keeps the player from trying to buffer a
      // duration or restore a playback position.
      liveStream: true,
      // Some providers only serve the stream with the user agent or referrer
      // recorded in the API; without them playback fails with a 403.
      headers: headers.isEmpty ? null : headers,
    );
  }

  void _onPlayerEvent(int attempt, PlayerEvent event) {
    if (attempt != _attempt || !mounted) return;
    if (event.betterPlayerEventType == PlayerEventType.exception) {
      _handleAttemptFailure(attempt);
    }
  }

  void _handleAttemptFailure(int failedAttempt) {
    if (!mounted || failedAttempt != _attempt) return;

    // Bump _attempt before detaching/disposing so duplicate or late events from
    // the dying controller are ignored while _postEvent finishes iterating.
    _attempt++;
    final oldController = _controller;
    final oldListener = _controllerListener;
    unawaited(
      Future.microtask(() {
        oldController
          ..removeEventsListener(oldListener)
          ..dispose();
      }),
    );

    final nextIndex = failedAttempt + 1;
    if (nextIndex >= widget.streams.length) {
      if (_inInitState) {
        _exhausted = true;
      } else {
        setState(() => _exhausted = true);
      }
      return;
    }

    debugPrint(
      'Tiwee: source failed, trying ${nextIndex + 1}/'
      '${widget.streams.length} for ${widget.title}',
    );
    unawaited(_startAttempt(nextIndex));
    if (!_inInitState && mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _controller
      ..removeEventsListener(_controllerListener)
      ..dispose();
    // Fullscreen may have locked the device to landscape.
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The sleep timer running out closes the player — that is the whole point
    // of the setting, so it has to reach playback from anywhere in the app.
    ref.listen<int>(sleepTimerExpiredProvider, (previous, next) {
      if (previous == next || !mounted) return;

      if (!_exhausted && _controller.isEngineReady) {
        unawaited(_controller.pause());
      }
      Navigator.of(context).maybePop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sleep timer ended playback')),
      );
    });

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: _exhausted
                  ? _PlaybackMessage(
                      title: widget.title,
                      message: widget.streams.length == 1
                          ? 'The only source for this channel is offline.'
                          : 'All ${widget.streams.length} sources for this '
                                'channel are offline.',
                    )
                  : BetterPlayer(
                      key: ValueKey(_attempt),
                      controller: _controller,
                    ),
            ),
            Positioned(
              top: 4,
              left: 4,
              child: IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back),
                color: Colors.white,
                tooltip: 'Back',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlaybackMessage extends StatelessWidget {
  const _PlaybackMessage({required this.title, this.message});

  final String title;
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.tv_off, color: Colors.white54, size: 56),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 18),
          ),
          const SizedBox(height: 8),
          Text(
            message ?? 'This channel could not be played.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white54),
          ),
        ],
      ),
    );
  }
}
