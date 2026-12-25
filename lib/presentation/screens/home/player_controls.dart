import 'package:flutter/material.dart';
import 'package:tiwee/core/consts.dart';
import 'package:tiwee/core/utils/stream_quality.dart';

/// IPTVify-style player controls overlay for full-screen channel playback.
class PlayerControls extends StatelessWidget {
  const PlayerControls({
    required this.title,
    required this.visible,
    required this.playing,
    required this.buffering,
    required this.muted,
    required this.fullScreen,
    required this.sourceIndex,
    required this.sourceCount,
    required this.canRetry,
    required this.qualityChoices,
    required this.selectedQuality,
    required this.onSelectQuality,
    required this.sourceQualities,
    required this.onBack,
    required this.onTogglePlay,
    required this.onToggleMute,
    required this.onToggleFullScreen,
    required this.onSelectSource,
    required this.onInteraction,
    required this.onSourcePickerChanged,
    required this.playFocusNode,
    super.key,
  });

  final String title;
  final bool visible;
  final bool playing;
  final bool buffering;
  final bool muted;
  final bool fullScreen;
  final int sourceIndex;
  final int sourceCount;

  /// Every source has failed: the main button starts over.
  final bool canRetry;
  final List<int> qualityChoices;
  final int selectedQuality;
  final ValueChanged<int> onSelectQuality;
  final List<String?> sourceQualities;
  final VoidCallback onBack;
  final VoidCallback onTogglePlay;
  final VoidCallback onToggleMute;
  final VoidCallback onToggleFullScreen;
  final ValueChanged<int> onSelectSource;
  final VoidCallback onInteraction;
  final ValueChanged<bool> onSourcePickerChanged;
  final FocusNode playFocusNode;

  void _showInfo(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1B1633),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Live',
                style: TextStyle(color: Colors.white70, fontSize: 14),
              ),
              if (sourceCount > 1) ...[
                const SizedBox(height: 4),
                Text(
                  'Source ${sourceIndex + 1} of $sourceCount',
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showSources(BuildContext context) {
    onSourcePickerChanged(true);
    // Where a remote starts, also when no row is ticked.
    final focusedQuality = qualityChoices.contains(selectedQuality)
        ? selectedQuality
        : qualityChoices.first;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFF1B1633),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.8,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Text(
                  'Quality',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              if (qualityChoices.length == 1)
                ListTile(
                  title: Text(
                    qualityChoices.single == 0
                        ? 'Set automatically'
                        : '${qualityLabel(qualityChoices.single)} · '
                              'the only quality',
                    style: const TextStyle(color: Colors.white54),
                  ),
                )
              else
                for (final h in qualityChoices)
                  ListTile(
                    key: Key('quality-$h'),
                    autofocus: h == focusedQuality,
                    title: Text(
                      qualityLabel(h),
                      style: TextStyle(
                        color: h == selectedQuality ? kPurple : Colors.white,
                      ),
                    ),
                    trailing: h == selectedQuality
                        ? const Icon(Icons.check, color: kPurple)
                        : null,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      onSelectQuality(h);
                    },
                  ),
              if (sourceCount > 1 || canRetry) ...[
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
                  child: Text(
                    'Source',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                for (var i = 0; i < sourceCount; i++)
                  ListTile(
                    autofocus: qualityChoices.length == 1 && i == sourceIndex,
                    title: Text(
                      'Source ${i + 1}',
                      style: TextStyle(
                        color: i == sourceIndex ? kPurple : Colors.white,
                      ),
                    ),
                    subtitle:
                        (i < sourceQualities.length &&
                            sourceQualities[i] != null &&
                            sourceQualities[i]!.isNotEmpty)
                        ? Text(
                            sourceQualities[i]!,
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 12,
                            ),
                          )
                        : null,
                    trailing: i == sourceIndex
                        ? const Icon(Icons.check, color: kPurple)
                        : null,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      onSelectSource(i);
                    },
                  ),
              ],
            ],
          ),
        ),
      ),
    ).whenComplete(() {
      onSourcePickerChanged(false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 420;

    return IgnorePointer(
      ignoring: !visible,
      child: ExcludeFocus(
        excluding: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          child: Listener(
            onPointerDown: (_) => onInteraction(),
            behavior: HitTestBehavior.translucent,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const Align(alignment: Alignment.topCenter, child: _TopShade()),
                Align(
                  alignment: Alignment.topCenter,
                  child: SafeArea(
                    bottom: false,
                    minimum: narrow
                        ? const EdgeInsets.fromLTRB(12, 12, 4, 0)
                        : const EdgeInsets.fromLTRB(32, 22, 24, 0),
                    child: _buildTopRow(context, narrow: narrow),
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: SafeArea(
                    top: false,
                    minimum: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: _buildBar(narrow: narrow),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopRow(BuildContext context, {required bool narrow}) {
    return Row(
      children: [
        _RoundButton(
          key: const Key('player-back'),
          size: 54,
          ring: 54,
          ringColor: Colors.white54,
          icon: const CustomPaint(
            size: Size(20, 16),
            painter: _BackArrowPainter(),
          ),
          tooltip: 'Back',
          onPressed: onBack,
        ),
        SizedBox(width: narrow ? 12 : 22),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  height: 1.25,
                  fontWeight: FontWeight.w700,
                ),
              ),
              DefaultTextStyle.merge(
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _soft,
                  fontSize: 16,
                  height: 1.4,
                  fontWeight: FontWeight.w300,
                ),
                child: Row(
                  children: [
                    const Flexible(child: Text('Live')),
                    if (sourceCount > 1) ...[
                      const Text(' · '),
                      Flexible(
                        child: Text(
                          'Source ${sourceIndex + 1} of $sourceCount',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        _RoundButton(
          key: const Key('player-info'),
          icon: const Icon(Icons.error, color: _soft, size: 25),
          tooltip: 'Channel info',
          onPressed: () => _showInfo(context),
        ),
        SizedBox(width: narrow ? 0 : 10),
        _RoundButton(
          key: const Key('player-sources'),
          icon: const Icon(Icons.settings_rounded, color: _soft, size: 25),
          tooltip: 'Settings',
          onPressed: () => _showSources(context),
        ),
      ],
    );
  }

  Widget _buildBar({required bool narrow}) {
    return Container(
      key: const Key('player-bar'),
      height: 68,
      padding: const EdgeInsets.fromLTRB(16, 0, 14, 0),
      decoration: const ShapeDecoration(
        color: Color(0xa6000000),
        shape: StadiumBorder(),
      ),
      child: Row(
        children: [
          _RoundButton(
            key: const Key('player-play-pause'),
            ring: 30,
            ringWidth: 1.8,
            focusNode: playFocusNode,
            icon: canRetry
                ? const Icon(
                    Icons.refresh_rounded,
                    color: Colors.white,
                    size: 18,
                  )
                : buffering
                ? const SizedBox.square(
                    dimension: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Icon(
                    playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
            tooltip: canRetry
                ? 'Retry'
                : playing
                ? 'Pause'
                : 'Play',
            onPressed: onTogglePlay,
          ),
          if (sourceCount > 1 && !narrow) ...[
            _RoundButton(
              key: const Key('player-prev-source'),
              icon: const Icon(
                Icons.skip_previous_rounded,
                color: Colors.white,
                size: 25,
              ),
              tooltip: 'Previous source',
              onPressed: () =>
                  onSelectSource((sourceIndex - 1 + sourceCount) % sourceCount),
            ),
            _RoundButton(
              key: const Key('player-next-source'),
              icon: const Icon(
                Icons.skip_next_rounded,
                color: Colors.white,
                size: 25,
              ),
              tooltip: 'Next source',
              onPressed: () => onSelectSource((sourceIndex + 1) % sourceCount),
            ),
          ],
          _RoundButton(
            key: const Key('player-mute'),
            icon: Icon(
              muted ? Icons.volume_off_outlined : Icons.volume_up_outlined,
              color: Colors.white,
              size: 24,
            ),
            tooltip: muted ? 'Unmute' : 'Mute',
            onPressed: onToggleMute,
          ),
          SizedBox(width: narrow ? 8 : 18),
          const _LiveBadge(),
          const SizedBox(width: 14),
          const Expanded(child: _LiveLine(key: Key('player-live-bar'))),
          SizedBox(width: narrow ? 6 : 18),
          _RoundButton(
            key: const Key('player-full-screen'),
            icon: Icon(
              fullScreen
                  ? Icons.fullscreen_exit_rounded
                  : Icons.fullscreen_rounded,
              color: Colors.white,
              size: 26,
            ),
            tooltip: fullScreen ? 'Exit full screen' : 'Full screen',
            onPressed: onToggleFullScreen,
          ),
        ],
      ),
    );
  }
}

/// The quieter white of the second line and the top icons.
const Color _soft = Color(0xd9ffffff);

/// Keeps the title readable on a bright picture.
class _TopShade extends StatelessWidget {
  const _TopShade();

  @override
  Widget build(BuildContext context) {
    return const IgnorePointer(
      child: SizedBox(
        height: 130,
        width: double.infinity,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x80000000), Colors.transparent],
            ),
          ),
        ),
      ),
    );
  }
}

/// A solid arrow head with a short line behind it.
class _BackArrowPainter extends CustomPainter {
  const _BackArrowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.height / 2;
    final head = Path()
      ..addPolygon([
        Offset(1.5, middle),
        Offset(10, middle - 5.5),
        Offset(10, middle + 5.5),
      ], true);
    final line = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawPath(head, Paint()..color = Colors.white)
      ..drawPath(head, line)
      ..drawLine(Offset(10, middle), Offset(size.width - 1, middle), line);
  }

  @override
  bool shouldRepaint(_BackArrowPainter oldDelegate) => false;
}

/// The red tag that marks live content all over the app.
class _LiveBadge extends StatelessWidget {
  const _LiveBadge();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xffd9504c),
        borderRadius: BorderRadius.circular(5),
      ),
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        child: Text(
          'LIVE',
          maxLines: 1,
          style: TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.4,
          ),
        ),
      ),
    );
  }
}

/// The time line of a live stream: always at its end.
class _LiveLine extends StatelessWidget {
  const _LiveLine({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 20,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            height: 3,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(1.5),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              width: 20,
              height: 20,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                // A lighter rim around the app's purple.
                gradient: RadialGradient(
                  colors: [kPurple, kPurple, Color(0xffb57bff)],
                  stops: [0, 0.72, 0.9],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoundButton extends StatefulWidget {
  const _RoundButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 44,
    this.ring,
    this.ringColor = Colors.white,
    this.ringWidth = 1,
    this.focusNode,
    super.key,
  });

  final Widget icon;
  final String tooltip;
  final VoidCallback onPressed;

  /// The side of the area that takes taps and shows the focus.
  final double size;

  /// The diameter of the circle drawn around [icon], if there is one.
  final double? ring;
  final Color ringColor;
  final double ringWidth;
  final FocusNode? focusNode;

  @override
  State<_RoundButton> createState() => _RoundButtonState();
}

class _RoundButtonState extends State<_RoundButton> {
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addHighlightModeListener(_onHighlightMode);
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_onHighlightMode);
    super.dispose();
  }

  void _onHighlightMode(FocusHighlightMode mode) => setState(() {});

  @override
  Widget build(BuildContext context) {
    // Play holds the focus from the start; on a touch screen that means nothing.
    final highlighted =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        label: widget.tooltip,
        child: SizedBox.square(
          dimension: widget.size,
          child: Material(
            shape: CircleBorder(
              side: highlighted
                  ? const BorderSide(color: Colors.white, width: 2.5)
                  : BorderSide.none,
            ),
            color: highlighted ? Colors.white24 : Colors.transparent,
            child: InkWell(
              focusNode: widget.focusNode,
              onFocusChange: (focused) => setState(() => _focused = focused),
              customBorder: const CircleBorder(),
              onTap: widget.onPressed,
              child: Center(
                child: widget.ring == null
                    ? widget.icon
                    : Container(
                        width: widget.ring,
                        height: widget.ring,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: widget.ringColor,
                            width: widget.ringWidth,
                          ),
                        ),
                        child: widget.icon,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
