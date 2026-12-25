import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:tiwee/core/consts.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/gen/assets.gen.dart';

/// Corner radius of a Home card, shared with its focus ring.
const double kBigCardRadius = 20;

/// Menu tile for a channel group.
///
/// Everything inside is bounded: the icon gets a fixed box so tiles line up
/// with each other, and both text rows can shrink. The previous version sized
/// the count row with no flex, which overflowed the tile as soon as a group had
/// five-digit counts — "10469 Channels" needs more width than a half-screen
/// tile has.
class BigCardChannels extends StatelessWidget {
  const BigCardChannels({
    required this.icon,
    required this.text,
    required this.channelsCount,
    super.key,
    this.isLiveCard = false,
    this.dotColor = kPurple,
  });

  static const double _iconExtent = 40;

  final SvgGenImage icon;
  final String text;
  final int channelsCount;
  final bool isLiveCard;

  /// Colour of the dot before the count, while the group has channels.
  final Color dotColor;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(kBigCardRadius),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => Padding(
          padding: EdgeInsets.fromLTRB(
            (constraints.maxWidth * 0.16).clamp(14.0, 32.0),
            18,
            12,
            10,
          ),
          // Icon, title and count sit together, a little below the middle.
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                height: _iconExtent,
                width: _iconExtent,
                child: icon.svg(),
              ),
              const SizedBox(height: 14),
              Flexible(
                flex: 3,
                child: _Title(text: text, isLiveCard: isLiveCard),
              ),
              const SizedBox(height: 4),
              Flexible(
                flex: 2,
                child: _CountRow(count: channelsCount, dotColor: dotColor),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title({required this.text, required this.isLiveCard});

  final String text;
  final bool isLiveCard;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      fontSize: 20,
      fontWeight: FontWeight.w500,
      color: Colors.white,
    );

    if (!isLiveCard) {
      return LayoutBuilder(
        builder: (context, constraints) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth),
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
        ),
      );
    }

    // "Live Tv" renders the first word as a badge; fall back to plain text if
    // the title is ever a single word.
    final words = text.split(' ');
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              color: const Color(0xffE85A49),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 1, horizontal: 7),
              child: Text(
                words.first,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          if (words.length > 1) ...[
            const SizedBox(width: 8),
            Text(
              words.sublist(1).join(' '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ],
        ],
      ),
    );
  }
}

class _CountRow extends StatelessWidget {
  const _CountRow({required this.count, required this.dotColor});

  final int count;
  final Color dotColor;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            // Grey reads as "nothing here".
            decoration: BoxDecoration(
              color: count == 0 ? Colors.grey : dotColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '${NumberFormat.decimalPattern().format(count)} Channels',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, color: Colors.white38),
          ),
        ],
      ),
    );
  }
}
