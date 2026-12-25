import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// The marks of the dial, evenly spaced, so that slow speeds, where a little
/// makes a difference, get most of the room.
const List<int> _marks = [0, 1, 5, 10, 20, 30, 50, 75, 100];

/// The dial opens downwards: 240 degrees, from lower left to lower right.
const double _startAngle = 150 * math.pi / 180;
const double _sweepAngle = 240 * math.pi / 180;

/// Where a speed is on the dial, from 0 at its start to 1 at its end.
double speedGaugeFraction(double megabytesPerSecond) {
  if (megabytesPerSecond <= 0) return 0;
  for (var i = 1; i < _marks.length; i++) {
    if (megabytesPerSecond <= _marks[i]) {
      final within =
          (megabytesPerSecond - _marks[i - 1]) / (_marks[i] - _marks[i - 1]);
      return (i - 1 + within) / (_marks.length - 1);
    }
  }
  return 1;
}

/// The speedometer of the speed test.
class SpeedGauge extends StatelessWidget {
  const SpeedGauge({required this.megabytesPerSecond, super.key});

  final double megabytesPerSecond;

  /// Width over height; the open part of the dial is left out below.
  static const double aspectRatio = 1.4;

  @override
  Widget build(BuildContext context) {
    final speed = megabytesPerSecond.toStringAsFixed(1);
    return Semantics(
      label: '$speed megabytes per second',
      excludeSemantics: true,
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return Stack(
              children: [
                Positioned.fill(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: speedGaugeFraction(megabytesPerSecond)),
                    duration: const Duration(milliseconds: 350),
                    curve: Curves.easeOut,
                    builder: (context, fraction, _) => CustomPaint(
                      painter: _GaugePainter(
                        fraction: fraction,
                        labelStyle: DefaultTextStyle.of(context).style,
                      ),
                    ),
                  ),
                ),
                // Part of the drawing, so it scales with the dial and not with
                // the text size.
                Positioned(
                  left: width * 0.25,
                  right: width * 0.25,
                  top: width * 0.53,
                  height: width * 0.16,
                  child: FittedBox(
                    child: Column(
                      children: [
                        Text(
                          speed,
                          textScaler: TextScaler.noScaling,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 34,
                            height: 1.1,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Text(
                          'MB/s',
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(color: Colors.white54, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({required this.fraction, required this.labelStyle});

  final double fraction;
  final TextStyle labelStyle;

  static const _colors = [
    Color(0xffe03a2f),
    Color(0xffee6a35),
    Color(0xffe59b3f),
    Color(0xffb9c43c),
    Color(0xff4fbf5b),
    Color(0xff2ecc71),
  ];
  static const _stops = [0.0, 0.25, 0.38, 0.5, 0.75, 1.0];

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.width * 0.36;
    final center = Offset(size.width / 2, size.width * 0.45);
    Offset at(double angle, double distance) =>
        center + Offset.fromDirection(angle, distance);

    final arc = Rect.fromCircle(center: center, radius: radius);
    canvas.drawArc(
      arc,
      _startAngle,
      _sweepAngle,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * 0.035
        ..shader = const SweepGradient(
          endAngle: _sweepAngle,
          colors: _colors,
          stops: _stops,
          transform: GradientRotation(_startAngle),
        ).createShader(arc),
    );

    final dot = Paint()..color = Colors.white24;
    for (var i = 0; i <= 80; i++) {
      canvas.drawCircle(
        at(_startAngle + _sweepAngle * i / 80, radius * 0.92),
        radius * 0.006,
        dot,
      );
    }

    final nearest = (fraction * (_marks.length - 1)).round();
    for (var i = 0; i < _marks.length; i++) {
      final label = TextPainter(
        text: TextSpan(
          text: '${_marks[i]}MB',
          style: labelStyle.copyWith(
            color: i == nearest ? Colors.white : Colors.white38,
            fontSize: radius * 0.095,
            fontWeight: i == nearest ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final angle = _startAngle + _sweepAngle * i / (_marks.length - 1);
      // Pushed out by its own size, so every label keeps the same gap.
      final out =
          radius * 1.09 +
          math.cos(angle).abs() * label.width / 2 +
          math.sin(angle).abs() * label.height / 2;
      label
        ..paint(
          canvas,
          at(angle, out) - Offset(label.width / 2, label.height / 2),
        )
        ..dispose();
    }

    final angle = _startAngle + _sweepAngle * fraction;
    canvas.drawCircle(
      at(angle, radius),
      radius * 0.045,
      Paint()..color = Colors.white,
    );

    // Narrow at the tip, wide and fading towards the middle.
    final across = Offset.fromDirection(angle + math.pi / 2);
    final tip = at(angle, radius * 0.77);
    final base = at(angle, radius * 0.06);
    canvas.drawPath(
      Path()..addPolygon([
        tip + across * (radius * 0.012),
        tip - across * (radius * 0.012),
        base - across * (radius * 0.06),
        base + across * (radius * 0.06),
      ], true),
      Paint()
        ..shader = ui.Gradient.linear(
          tip,
          base,
          const [Colors.white, Colors.white, Color(0x00ffffff)],
          const [0, 0.35, 1],
        ),
    );
  }

  @override
  bool shouldRepaint(_GaugePainter old) =>
      old.fraction != fraction || old.labelStyle != labelStyle;
}
