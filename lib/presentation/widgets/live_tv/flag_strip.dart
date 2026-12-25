import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:circle_flags/circle_flags.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:tiwee/core/consts.dart';

/// A country with channels, as [FlagStrip] shows it.
@immutable
class FlagEntry {
  const FlagEntry({
    required this.code,
    required this.name,
    required this.count,
  });

  final String code;
  final String name;

  /// How many channels it has.
  final int count;

  @override
  bool operator ==(Object other) =>
      other is FlagEntry &&
      code == other.code &&
      name == other.name &&
      count == other.count;

  @override
  int get hashCode => Object.hash(code, name, count);
}

/// Puts the first item in the middle and the following ones by turns on its
/// right and left, so the biggest countries surround the biggest.
List<T> centerOut<T>(List<T> items) => [
  for (var i = items.length - 1; i > 0; i--)
    if (i.isEven) items[i],
  if (items.isNotEmpty) items.first,
  for (var i = 1; i < items.length; i += 2) items[i],
];

/// The round flag of the country [code].
///
/// iptv-org calls the United Kingdom UK, where the flags follow ISO's GB.
class CountryFlag extends StatelessWidget {
  const CountryFlag(this.code, {required this.size, super.key});

  final String code;
  final double size;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    // Seen for the moment the picture takes to load.
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      color: Colors.white10,
    ),
    child: CircleFlag(
      code.toUpperCase() == 'UK' ? 'gb' : code.toLowerCase(),
      size: size,
    ),
  );
}

const double _bigFlag = 68;
const double _smallFlag = 40;

/// The white ring around the big flag, with its dark gap.
const double _ring = 84;

/// From the middle of the big flag to the middle of the ones beside it.
const double _firstStep = 98;

/// From one small flag to the next: as much as shows five on each side.
const double _minStep = 60;
const double _maxStep = 76;

/// From this many countries on the row goes round.
const int _loopFrom = 12;

/// One row of round flags: the selected one big and ringed in the middle, the
/// others small with their channel count underneath, fading out to both sides.
///
/// Swipe, or press left and right, to change the selection. A tap selects a
/// flag; a tap on the selected one, or Select, calls [onOpen].
class FlagStrip extends StatefulWidget {
  const FlagStrip({
    required this.entries,
    required this.selectedIndex,
    required this.onSelected,
    required this.onOpen,
    super.key,
  });

  /// Never empty.
  final List<FlagEntry> entries;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onOpen;

  @override
  State<FlagStrip> createState() => _FlagStripState();
}

class _FlagStripState extends State<FlagStrip>
    with SingleTickerProviderStateMixin {
  /// The place in the row that is in the middle. When the row goes round this
  /// keeps counting past the ends; [_indexOf] gives the entry.
  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: widget.selectedIndex.toDouble(),
  );
  late int _target = widget.selectedIndex;
  bool _focusShown = false;

  /// Kept, so that moving the row does not rebuild the pictures.
  final Map<String, Widget> _flags = {};

  int get _count => widget.entries.length;
  bool get _loops => _count >= _loopFrom;
  int _indexOf(int place) => place % _count;

  @override
  void didUpdateWidget(FlagStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    final reordered = !listEquals(
      [for (final entry in oldWidget.entries) entry.code],
      [for (final entry in widget.entries) entry.code],
    );
    // Another order, or a choice made elsewhere: go there at once.
    if (reordered || widget.selectedIndex != _indexOf(_target)) {
      _target = widget.selectedIndex;
      _position.value = _target.toDouble();
    }
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  int _limit(int place) => _loops ? place : place.clamp(0, _count - 1);

  void _aim(int place) {
    final target = _limit(place);
    if (target == _target) return;
    _target = target;
    widget.onSelected(_indexOf(target));
  }

  void _moveTo(int place) {
    _aim(place);
    if (MediaQuery.disableAnimationsOf(context)) {
      _position.value = _target.toDouble();
      return;
    }
    unawaited(
      _position.animateTo(
        _target.toDouble(),
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final step = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft => -1,
      LogicalKeyboardKey.arrowRight => 1,
      _ => 0,
    };
    if (step == 0) return KeyEventResult.ignored;
    if (event is! KeyUpEvent) _moveTo(_target + step);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    // A little bigger on tablets and big screens.
    final scale = (MediaQuery.sizeOf(context).shortestSide / 402).clamp(
      1.0,
      1.6,
    );
    final countHeight = MediaQuery.textScalerOf(context).scale(12) * 1.4;
    final height = math.max(
      _ring * scale,
      (_ring + _smallFlag) / 2 * scale + 6 + countHeight,
    );

    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: FocusableActionDetector(
        autofocus: true,
        onShowFocusHighlight: (shown) => setState(() => _focusShown = shown),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onOpen();
              return null;
            },
          ),
        },
        child: SizedBox(
          height: height,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final half = constraints.maxWidth / 2;
              final step = ((half - (_firstStep + _smallFlag / 2 + 4) * scale) /
                      4)
                  .clamp(_minStep * scale, _maxStep * scale);
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onHorizontalDragDown: (_) => _position.stop(),
                onHorizontalDragCancel: () => _moveTo(_target),
                onHorizontalDragUpdate: (details) {
                  final place = _position.value - details.delta.dx / step;
                  _position.value = _loops
                      ? place
                      : place.clamp(0, _count - 1).toDouble();
                  _aim(_position.value.round());
                },
                onHorizontalDragEnd: (details) => _moveTo(
                  (_position.value -
                          details.velocity.pixelsPerSecond.dx * 0.12 / step)
                      .round(),
                ),
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (bounds) => const LinearGradient(
                    colors: [
                      Color(0x26000000),
                      Colors.black,
                      Colors.black,
                      Color(0x26000000),
                    ],
                    stops: [0, 0.2, 0.8, 1],
                  ).createShader(bounds),
                  child: AnimatedBuilder(
                    animation: _position,
                    builder: (context, _) =>
                        _row(half, step, scale, height, countHeight),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _row(
    double half,
    double step,
    double scale,
    double height,
    double countHeight,
  ) {
    final position = _position.value;
    // Never the same country twice, however wide the window is.
    final perSide = math.min(
      ((half - _firstStep * scale) / step).ceil() + 1,
      _loops ? (_count - 1) ~/ 2 : _count,
    );
    final first = (position - perSide - 0.5).floor() + 1;
    final last = (position + perSide + 0.5).ceil() - 1;

    return Stack(
      children: [
        for (var place = first; place <= last; place++)
          if (_loops || (place >= 0 && place < _count))
            _item(place, place - position, half, step, scale, height,
                countHeight),
      ],
    );
  }

  Widget _item(
    int place,
    double distance,
    double half,
    double step,
    double scale,
    double height,
    double countHeight,
  ) {
    final entry = widget.entries[_indexOf(place)];
    final away = distance.abs();
    // 0 in the middle, 1 from the first small flag on.
    final small = math.min(away, 1).toDouble();
    final offset =
        distance.sign *
        (small * _firstStep * scale + math.max(0, away - 1) * step);
    final width = lerpDouble(_ring * scale, step, small)!;
    final ring = (1 - away * 2).clamp(0.0, 1.0);

    return Positioned(
      key: Key('flag-${entry.code}'),
      left: half + offset - width / 2,
      width: width,
      top: 0,
      height: height,
      child: Semantics(
        button: true,
        selected: place == _target,
        label: entry.name,
        value: channelCountLabel(entry.count),
        excludeSemantics: true,
        onTap: () => _onTap(place),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _onTap(place),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              if (ring > 0)
                Opacity(
                  opacity: ring,
                  child: Container(
                    width: _ring * scale,
                    height: _ring * scale,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                      boxShadow: [
                        // Where a remote is: the ring itself is always there.
                        if (_focusShown)
                          const BoxShadow(
                            color: kPurple,
                            blurRadius: 18,
                            spreadRadius: 2,
                            blurStyle: BlurStyle.outer,
                          ),
                      ],
                    ),
                  ),
                ),
              Positioned(
                top: (_ring - _bigFlag) / 2 * scale,
                child: Transform.scale(
                  scale: lerpDouble(1, _smallFlag / _bigFlag, small),
                  child: _flags.putIfAbsent(
                    '${entry.code} $scale',
                    () => RepaintBoundary(
                      child: CountryFlag(entry.code, size: _bigFlag * scale),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: (_ring + _smallFlag) / 2 * scale + 6,
                left: 2,
                right: 2,
                height: countHeight,
                child: Opacity(
                  opacity: small,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      NumberFormat.decimalPattern().format(entry.count),
                      maxLines: 1,
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _onTap(int place) {
    if (place == _target) {
      widget.onOpen();
    } else {
      _moveTo(place);
    }
  }
}

/// "435 Channels", as under the selected country.
String channelCountLabel(int count) =>
    '${NumberFormat.decimalPattern().format(count)} '
    '${count == 1 ? 'Channel' : 'Channels'}';
