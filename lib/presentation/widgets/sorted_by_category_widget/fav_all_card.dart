import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:tiwee/presentation/widgets/focusable_tile.dart';
import 'package:tiwee/presentation/widgets/live_tv/live_tv_glyphs.dart';

/// The Fav and All pills in the bottom corners of the Live TV screen.
///
/// As wide as its content; where there is less room, the content shrinks.
class FavAllCard extends StatelessWidget {
  const FavAllCard({
    required this.text,
    required this.count,
    required this.glyph,
    super.key,
    this.onTap,
  });

  final String text;
  final int count;
  final LiveTvGlyph glyph;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return FocusableTile(
      borderRadius: 15,
      semanticLabel: text,
      onTap: onTap,
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(15),
          color: Colors.black.withValues(alpha: 0.5),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              LiveTvIcon(glyph),
              const SizedBox(width: 10),
              Text(
                text,
                style: const TextStyle(color: Colors.white, fontSize: 17),
              ),
              const SizedBox(width: 28),
              Text(
                NumberFormat.decimalPattern().format(count),
                style: const TextStyle(color: Colors.white70, fontSize: 15),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
