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
              for (final h in qualityChoices)
                ListTile(
                  autofocus: h == selectedQuality,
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
    final elementGap = narrow ? 4.0 : 8.0;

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
                // Top scrim gradient
                const Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 90,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.black54, Colors.transparent],
                        ),
                      ),
                    ),
                  ),
                ),
                // Bottom scrim gradient
                const Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  height: 90,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [Colors.black54, Colors.transparent],
                        ),
                      ),
                    ),
                  ),
                ),
                // Top row
                Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                    child: Row(
                      children: [
                        _RoundButton(
                          size: 48,
                          outlined: true,
                          icon: const Icon(
                            Icons.arrow_back,
                            color: Colors.white,
                            size: 24,
                          ),
                          tooltip: 'Back',
                          key: const Key('player-back'),
                          onPressed: onBack,
                        ),
                        SizedBox(width: narrow ? 4 : 14),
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
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  const Flexible(
                                    child: Text(
                                      'Live',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Colors.white70,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                  if (sourceCount > 1) ...[
                                    const Text(
                                      ' · ',
                                      style: TextStyle(
                                        color: Colors.white38,
                                        fontSize: 14,
                                      ),
                                    ),
                                    Flexible(
                                      child: Text(
                                        'Source ${sourceIndex + 1} of $sourceCount',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white70,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                        SizedBox(width: elementGap),
                        _RoundButton(
                          size: 40,
                          outlined: false,
                          icon: const Icon(
                            Icons.info,
                            color: Colors.white,
                            size: 22,
                          ),
                          tooltip: 'Channel info',
                          key: const Key('player-info'),
                          onPressed: () => _showInfo(context),
                        ),
                        SizedBox(width: elementGap),
                        _RoundButton(
                          size: 40,
                          outlined: false,
                          icon: const Icon(
                            Icons.settings,
                            color: Colors.white,
                            size: 22,
                          ),
                          tooltip: 'Settings',
                          key: const Key('player-sources'),
                          onPressed: () => _showSources(context),
                        ),
                      ],
                    ),
                  ),
                ),
                // Bottom bar
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    height: 56,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: const Color(0x80101020),
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: Row(
                      children: [
                        _RoundButton(
                          size: 36,
                          outlined: true,
                          focusNode: playFocusNode,
                          icon: canRetry
                              ? const Icon(
                                  Icons.refresh_rounded,
                                  color: Colors.white,
                                  size: 20,
                                )
                              : buffering
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Icon(
                                  playing
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                          tooltip: canRetry
                              ? 'Retry'
                              : playing
                              ? 'Pause'
                              : 'Play',
                          key: const Key('player-play-pause'),
                          onPressed: onTogglePlay,
                        ),
                        if (sourceCount > 1 && !narrow) ...[
                          _RoundButton(
                            size: 36,
                            outlined: false,
                            icon: const Icon(
                              Icons.skip_previous_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                            tooltip: 'Previous source',
                            key: const Key('player-prev-source'),
                            onPressed: () => onSelectSource(
                              (sourceIndex - 1 + sourceCount) % sourceCount,
                            ),
                          ),
                          _RoundButton(
                            size: 36,
                            outlined: false,
                            icon: const Icon(
                              Icons.skip_next_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                            tooltip: 'Next source',
                            key: const Key('player-next-source'),
                            onPressed: () =>
                                onSelectSource((sourceIndex + 1) % sourceCount),
                          ),
                        ],
                        _RoundButton(
                          size: 36,
                          outlined: false,
                          icon: Icon(
                            muted
                                ? Icons.volume_off_outlined
                                : Icons.volume_up_outlined,
                            color: Colors.white,
                            size: 22,
                          ),
                          tooltip: muted ? 'Unmute' : 'Mute',
                          key: const Key('player-mute'),
                          onPressed: onToggleMute,
                        ),
                        const SizedBox(width: 14),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: Colors.red,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Text(
                              'LIVE',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SizedBox(
                            height: 20,
                            key: const Key('player-live-bar'),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Positioned.fill(
                                  child: Center(
                                    child: Container(
                                      height: 2,
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(1),
                                      ),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  right: 0,
                                  top: 2,
                                  child: Container(
                                    width: 16,
                                    height: 16,
                                    decoration: BoxDecoration(
                                      color: kPurple,
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: kPurple.withValues(alpha: 0.5),
                                          blurRadius: 8,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        SizedBox(width: elementGap),
                        _RoundButton(
                          size: 36,
                          outlined: false,
                          icon: Icon(
                            fullScreen
                                ? Icons.fullscreen_exit_rounded
                                : Icons.fullscreen_rounded,
                            color: Colors.white,
                            size: 24,
                          ),
                          tooltip: fullScreen
                              ? 'Exit full screen'
                              : 'Full screen',
                          key: const Key('player-full-screen'),
                          onPressed: onToggleFullScreen,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatefulWidget {
  const _RoundButton({
    required this.size,
    required this.outlined,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.focusNode,
    super.key,
  });

  final double size;
  final bool outlined;
  final Widget icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final FocusNode? focusNode;

  @override
  State<_RoundButton> createState() => _RoundButtonState();
}

class _RoundButtonState extends State<_RoundButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final borderWidth = _focused ? 3.0 : 1.5;

    final Widget child = SizedBox(
      width: widget.size,
      height: widget.size,
      child: Material(
        shape: const CircleBorder(),
        color: Colors.transparent,
        child: InkWell(
          focusNode: widget.focusNode,
          onFocusChange: (focused) => setState(() => _focused = focused),
          customBorder: const CircleBorder(),
          onTap: widget.onPressed,
          child: Center(child: widget.icon),
        ),
      ),
    );

    final Widget button = widget.outlined
        ? DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: borderWidth),
            ),
            child: child,
          )
        : DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: _focused ? Colors.white : Colors.transparent,
                width: 2,
              ),
            ),
            child: child,
          );

    return Tooltip(
      message: widget.tooltip,
      child: Semantics(button: true, label: widget.tooltip, child: button),
    );
  }
}
