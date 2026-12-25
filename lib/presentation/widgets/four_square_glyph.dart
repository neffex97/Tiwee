import 'package:flutter/material.dart';

/// The Multi-Screen mark of the design: four squares, the top right one dim.
class FourSquareGlyph extends StatelessWidget {
  const FourSquareGlyph({required this.size, super.key});

  final double size;

  @override
  Widget build(BuildContext context) {
    // Sized like an icon: the squares sit inside the margin icons keep.
    final side = size * 0.36;

    Widget square(Color color) => SizedBox.square(
      dimension: side,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(side * 0.28),
        ),
      ),
    );

    return SizedBox.square(
      dimension: size,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: size * 0.1,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: size * 0.1,
              children: [square(Colors.white70), square(Colors.white38)],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: size * 0.1,
              children: [square(Colors.white70), square(Colors.white70)],
            ),
          ],
        ),
      ),
    );
  }
}
