import 'dart:async';

import 'package:better_player/better_player.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/core/utils/endless_stream.dart';
import 'package:tiwee/core/utils/sleep_timer.dart';
import 'package:tiwee/core/utils/stream_quality.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/gen/assets.gen.dart';
import 'package:tiwee/presentation/screens/home/player_controls.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// How long a source has to play before it earns another restart.
const Duration _steadyAfter = Duration(seconds: 30);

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
  late List<int> _order;
  int _pos = 0;
  List<int> _trackHeights = const [];
  List<PlayerAsmsTrack> _tracks = const [];
  int _attempt = 0;
  bool _exhausted = false;
  bool _inInitState = false;

  bool _controlsVisible = true;
  Timer? _hideTimer;
  bool _playing = true;
  bool _buffering = true;
  bool _muted = false;
  bool _fullScreen = false;
  bool _wasPortrait = false;
  int _sourceIndex = 0;

  /// What the streams opened so far turned out to offer, by source.
  final Map<int, List<int>> _knownHeights = {};

  /// Sources that did not play: their qualities are not offered.
  final Set<int> _failed = {};

  /// The current source has had its one restart.
  bool _restarted = false;
  Timer? _steady;
  bool _pickerOpen = false;

  final FocusNode _keyFocus = FocusNode(debugLabel: 'player keys');
  final FocusNode _playFocus = FocusNode(debugLabel: 'player play');

  @override
  void initState() {
    super.initState();
    _inInitState = true;
    final cap = ref.read(playerQualityProvider);
    _order = sourceOrder(
      widget.streams.length,
      startIndexForCap(widget.streams, cap),
    );
    _pos = 0;
    unawaited(_startAttempt(_order[0]));
    _inInitState = false;
    _keepAwake(true);
    _showControls();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _playFocus.requestFocus();
      }
    });
  }

  /// The player library only does this in its own full screen route, which the
  /// app's controls never open. Without the plugin, carry on.
  void _keepAwake(bool on) {
    unawaited(
      (on ? WakelockPlus.enable() : WakelockPlus.disable()).catchError((_) {}),
    );
  }

  void _showControls() {
    if (!mounted) return;
    _hideTimer?.cancel();
    final wasHidden = !_controlsVisible;
    setState(() {
      _controlsVisible = true;
    });
    if (wasHidden) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _controlsVisible) {
          _playFocus.requestFocus();
        }
      });
    }
    if (!_exhausted) {
      _hideTimer = Timer(const Duration(seconds: 4), () {
        if (!mounted) return;
        if (_playing && !_pickerOpen && !_exhausted) {
          setState(() {
            _controlsVisible = false;
          });
          _keyFocus.requestFocus();
        } else {
          _showControls();
        }
      });
    }
  }

  PlayerConfiguration _configuration() {
    return PlayerConfiguration(
      autoPlay: true,
      fit: BoxFit.contain,
      playerLogConfiguration: const PlayerLoggerConfiguration(
        logLevel: PlayerLogLevel.none,
      ),
      errorBuilder: (context, message) =>
          _PlaybackMessage(title: widget.title, message: message),
      controlsConfiguration: const PlayerControlsConfiguration(
        enableProgressBar: false,
        enableProgressText: false,
        enableSkips: false,
        enablePlaybackSpeed: false,
        showControls: false,
      ),
    );
  }

  Future<void> _startAttempt(int sourceIndex) async {
    _sourceIndex = sourceIndex;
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
      overriddenDuration: endlessStreamDuration(stream.url),
      // Some providers only serve the stream with the user agent or referrer
      // recorded in the API; without them playback fails with a 403.
      headers: headers.isEmpty ? null : headers,
    );
  }

  void _onPlayerEvent(int attempt, PlayerEvent event) {
    if (attempt != _attempt || !mounted) return;
    final type = event.betterPlayerEventType;
    if (type == PlayerEventType.exception) {
      _handleAttemptFailure(attempt);
    } else if (type == PlayerEventType.finished) {
      // A live stream that ends would leave its last picture on screen.
      _handleStreamEnd(attempt);
    } else if (type == PlayerEventType.play) {
      setState(() {
        _playing = true;
        _buffering = false;
      });
    } else if (type == PlayerEventType.pause) {
      setState(() {
        _playing = false;
      });
      _showControls();
    } else if (type == PlayerEventType.bufferingStart) {
      setState(() {
        _buffering = true;
      });
    } else if (type == PlayerEventType.metadataReady) {
      // Not on initialized: the library resets the track when setup completes,
      // which dropped the quality cap.
      setState(_syncTracks);
    } else if (type == PlayerEventType.bufferingEnd ||
        type == PlayerEventType.initialized) {
      if (type == PlayerEventType.initialized) {
        // On iOS mixing is a setting of the whole app, and Multi-Screen leaves
        // it on: other apps would be heard under the channel.
        _controller.setMixWithOthers(false);
        if (_muted) unawaited(_controller.setVolume(0));
        _steady?.cancel();
        _steady = Timer(_steadyAfter, () => _restarted = false);
      }
      setState(() {
        _buffering = false;
      });
    }
  }

  void _replaceController(int nextIndex) {
    _attempt++;
    _steady?.cancel();
    final oldController = _controller;
    final oldListener = _controllerListener;
    unawaited(
      Future.microtask(() {
        oldController
          ..removeEventsListener(oldListener)
          ..dispose();
      }),
    );

    _playing = true;
    _buffering = true;
    _tracks = const [];
    _trackHeights = const [];

    unawaited(_startAttempt(nextIndex));
    if (!_inInitState && mounted) {
      setState(() {});
    }
  }

  /// The server closed the connection. The source is likely to play again, so
  /// it gets one restart before the next one is tried.
  void _handleStreamEnd(int endedAttempt) {
    if (_exhausted) return;
    if (_restarted) {
      _handleAttemptFailure(endedAttempt);
      return;
    }
    _restarted = true;
    debugPrint('Tiwee: stream ended, opening it again for ${widget.title}');
    _replaceController(_sourceIndex);
  }

  void _handleAttemptFailure(int failedAttempt) {
    if (!mounted || failedAttempt != _attempt) return;

    _failed.add(_sourceIndex);
    final nextPos = _pos + 1;
    if (nextPos >= _order.length) {
      // Any of them can be tried again from here.
      _failed.clear();
      _hideTimer?.cancel();
      _steady?.cancel();
      _exhausted = true;
      _buffering = false;
      _controlsVisible = true;
      if (!_inInitState) setState(() {});
      return;
    }

    _pos = nextPos;
    _restarted = false;
    final nextIndex = _order[nextPos];
    debugPrint(
      'Tiwee: source failed, trying ${nextPos + 1}/'
      '${widget.streams.length} for ${widget.title}',
    );
    _replaceController(nextIndex);
  }

  void _syncTracks() {
    try {
      _tracks = List.of(_controller.betterPlayerAsmsTracks);
      _trackHeights = trackHeights(_tracks.map((t) => t.height));
      if (_trackHeights.isNotEmpty) _knownHeights[_sourceIndex] = _trackHeights;
      _applyQuality();
    } catch (_) {}
  }

  void _applyQuality() {
    final cap = ref.read(playerQualityProvider);
    if (!_controller.isEngineReady || _tracks.isEmpty) return;
    try {
      final target = targetHeight(_trackHeights, cap);
      if (target == null) {
        _controller.setTrack(PlayerAsmsTrack.defaultTrack());
      } else {
        PlayerAsmsTrack? bestTrack;
        int highestBitrate = -1;
        for (final track in _tracks) {
          if (track.height == target) {
            final bitrate = track.bitrate ?? 0;
            if (bitrate > highestBitrate) {
              highestBitrate = bitrate;
              bestTrack = track;
            }
          }
        }
        if (bestTrack != null) {
          _controller.setTrack(bestTrack);
        }
      }
    } catch (_) {}
  }

  /// The heights each source comes in: those of its stream once it was opened,
  /// before that the one the catalog gives. Empty when unknown or offline.
  List<List<int>> get _sourceHeights => [
    for (final (index, stream) in widget.streams.indexed)
      if (_failed.contains(index))
        const []
      else
        _knownHeights[index] ??
            [if (stream.qualityRank > 0) stream.qualityRank],
  ];

  /// The menu row that is in effect: a limit saved on another channel can lie
  /// between the heights of this one. -1 when the height is unknown.
  int _selectedQuality(int cap) => cap == 0
      ? 0
      : targetHeight(_sourceHeights[_sourceIndex], cap) ?? -1;

  void _selectQuality(int h) {
    final hadLimit = ref.read(playerQualityProvider) > 0;
    ref.read(playerQualityProvider.notifier).select(h);
    final source = switch (h) {
      > 0 => sourceForHeight(_sourceHeights, _sourceIndex, h),
      // Without a limit before, the source is the user's own choice.
      _ when hadLimit => bestSource(_sourceHeights, _sourceIndex),
      _ => _sourceIndex,
    };
    if (source != _sourceIndex || _exhausted) {
      _switchSource(source);
    } else {
      _applyQuality();
    }
    _showControls();
  }

  void _switchSource(int index) {
    if (index < 0 || index >= widget.streams.length) return;
    if (index == _sourceIndex && !_exhausted) return;
    _exhausted = false;
    _restarted = false;
    _failed.remove(index);
    _order = sourceOrder(widget.streams.length, index);
    _pos = 0;
    _replaceController(index);
    _showControls();
  }

  void _togglePlay() {
    if (_exhausted) {
      _switchSource(_order.first);
      return;
    }
    if (!_controller.isEngineReady) return;
    if (_controller.isPlaying() == true) {
      unawaited(_controller.pause());
    } else {
      unawaited(_controller.play());
    }
  }

  void _toggleMute() {
    if (_exhausted || !_controller.isEngineReady) return;
    setState(() {
      _muted = !_muted;
    });
    unawaited(_controller.setVolume(_muted ? 0 : 1));
  }

  void _toggleFullScreen() {
    setState(() {
      _fullScreen = !_fullScreen;
    });
    if (_fullScreen) {
      _wasPortrait = MediaQuery.orientationOf(context) == Orientation.portrait;
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      _restoreSystemUi();
    }
  }

  void _restoreSystemUi() {
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );
    unawaited(
      _allowAllOrientations(
        turnUpright:
            _wasPortrait && defaultTargetPlatform == TargetPlatform.iOS,
      ),
    );
  }

  /// Allowing every orientation again does not turn the screen of an iPhone
  /// back until the phone is moved, so [turnUpright] asks for portrait. That
  /// comes a moment later: iOS refuses it while only landscape is allowed, and
  /// does not apply the new setting at once.
  static Future<void> _allowAllOrientations({required bool turnUpright}) async {
    await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    if (!turnUpright) return;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
    ]);
    await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _steady?.cancel();
    _keyFocus.dispose();
    _playFocus.dispose();
    _controller
      ..removeEventsListener(_controllerListener)
      ..dispose();
    _keepAwake(false);
    if (_fullScreen) {
      _restoreSystemUi();
    } else {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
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
      // Down to the player first: an open sheet would take the pop instead.
      final route = ModalRoute.of(context);
      if (route != null && route.isActive) {
        Navigator.of(context)
          ..popUntil((other) => other == route)
          ..maybePop();
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sleep timer ended playback')),
      );
    });

    final visible = _controlsVisible || _exhausted;

    return Focus(
      focusNode: _keyFocus,
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent) {
          if (!_controlsVisible) {
            _showControls();
            final key = event.logicalKey;
            if (key == LogicalKeyboardKey.select ||
                key == LogicalKeyboardKey.enter ||
                key == LogicalKeyboardKey.arrowUp ||
                key == LogicalKeyboardKey.arrowDown ||
                key == LogicalKeyboardKey.arrowLeft ||
                key == LogicalKeyboardKey.arrowRight) {
              return KeyEventResult.handled;
            }
          } else {
            _showControls();
          }
        }
        return KeyEventResult.ignored;
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        // The picture fills the screen; the controls keep clear of the notch.
        body: Stack(
          children: [
            Center(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (_exhausted)
                    _PlaybackMessage(
                      title: widget.title,
                      message: widget.streams.length == 1
                          ? 'The only source for this channel is offline.'
                          : 'All ${widget.streams.length} sources for this '
                                'channel are offline.',
                    )
                  else
                    BetterPlayer(
                      key: ValueKey(_attempt),
                      controller: _controller,
                    ),
                  if (_buffering && !_exhausted)
                    IgnorePointer(
                      child: SizedBox(
                        width: 100,
                        child: Assets.animation.spinner.lottie(
                          width: 60,
                          repeat: true,
                          reverse: true,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // A sibling ABOVE the video, not a parent of it: on iOS the video
            // is a native platform view that claims every touch inside a
            // GestureDetector that wraps it, so taps never revealed the
            // controls. Hit testing stops at this opaque layer, so the
            // platform view never sees the touch.
            Positioned.fill(
              child: GestureDetector(
                key: const Key('player-tap-surface'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (_controlsVisible && !_exhausted) {
                    setState(() {
                      _controlsVisible = false;
                    });
                    _keyFocus.requestFocus();
                  } else {
                    _showControls();
                  }
                },
              ),
            ),
            Positioned.fill(
              child: PlayerControls(
                title: widget.title,
                visible: visible,
                playing: _playing,
                buffering: _buffering,
                muted: _muted,
                fullScreen: _fullScreen,
                sourceIndex: _sourceIndex,
                sourceCount: widget.streams.length,
                canRetry: _exhausted,
                qualityChoices: qualityChoices(
                  _sourceHeights.expand((heights) => heights),
                ),
                selectedQuality: _selectedQuality(
                  ref.watch(playerQualityProvider),
                ),
                onSelectQuality: _selectQuality,
                sourceQualities: [for (final s in widget.streams) s.quality],
                onBack: () => Navigator.of(context).maybePop(),
                onTogglePlay: _togglePlay,
                onToggleMute: _toggleMute,
                onToggleFullScreen: _toggleFullScreen,
                onSelectSource: _switchSource,
                onInteraction: _showControls,
                onSourcePickerChanged: (open) {
                  if (!mounted) return;
                  _pickerOpen = open;
                  if (open) {
                    _hideTimer?.cancel();
                  } else {
                    _showControls();
                  }
                },
                playFocusNode: _playFocus,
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
