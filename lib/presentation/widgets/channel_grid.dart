import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/presentation/widgets/channel_player.dart';
import 'package:tiwee/presentation/widgets/focusable_tile.dart';
import 'package:tiwee/presentation/widgets/tv_card.dart';

/// Lazily built, responsive grid of channels.
///
/// Countries can have hundreds of channels, so tiles are built on demand
/// instead of all at once, and the column count follows the available width
/// rather than being fixed at four.
class ChannelGrid extends StatelessWidget {
  const ChannelGrid({required this.channels, super.key});

  final List<ChannelEntity> channels;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      padding: _kGridPadding,
      physics: const BouncingScrollPhysics(),
      scrollCacheExtent: const ScrollCacheExtent.pixels(600),
      gridDelegate: _kGridDelegate,
      itemCount: channels.length,
      itemBuilder: (context, index) => _ChannelTile(channel: channels[index]),
    );
  }
}

/// [ChannelGrid] as a sliver, for screens whose header should scroll away with
/// the channels (a floating [SliverAppBar]) instead of eating a fixed slice of
/// short landscape windows.
class SliverChannelGrid extends StatelessWidget {
  const SliverChannelGrid({required this.channels, super.key});

  final List<ChannelEntity> channels;

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: _kGridPadding,
      sliver: SliverGrid.builder(
        gridDelegate: _kGridDelegate,
        itemCount: channels.length,
        itemBuilder: (context, index) => _ChannelTile(channel: channels[index]),
      ),
    );
  }
}

const EdgeInsets _kGridPadding = EdgeInsets.symmetric(
  horizontal: 4,
  vertical: 8,
);

const SliverGridDelegateWithMaxCrossAxisExtent _kGridDelegate =
    SliverGridDelegateWithMaxCrossAxisExtent(
  maxCrossAxisExtent: 170,
  childAspectRatio: 0.85,
);

class _ChannelTile extends StatelessWidget {
  const _ChannelTile({required this.channel});

  final ChannelEntity channel;

  @override
  Widget build(BuildContext context) {
    return FocusableTile(
      borderRadius: 16,
      semanticLabel: channel.name,
      onTap: () => launchChannelPlayer(context, channel),
      child: TvCard(channel: channel),
    );
  }
}
