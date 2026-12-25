import 'package:flutter/material.dart';

/// The menu button's mark: four small squares in a diamond, the left and right
/// ones bright and the top and bottom ones dim.
class AppMenuGlyph extends StatelessWidget {
  const AppMenuGlyph({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox.square(
      dimension: 24,
      child: Stack(
        children: [
          _Dot(Alignment.topCenter, Colors.white38),
          _Dot(Alignment.centerLeft, Colors.white),
          _Dot(Alignment.centerRight, Colors.white),
          _Dot(Alignment.bottomCenter, Colors.white38),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot(this.alignment, this.color);

  final Alignment alignment;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          color: color,
          borderRadius: const BorderRadius.all(Radius.circular(2)),
        ),
      ),
    );
  }
}
