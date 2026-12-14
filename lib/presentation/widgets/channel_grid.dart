import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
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
      childAspectRatio: 0.82,
    );

class _ChannelTile extends StatefulWidget {
  const _ChannelTile({required this.channel});

  final ChannelEntity channel;

  @override
  State<_ChannelTile> createState() => _ChannelTileState();
}

class _ChannelTileState extends State<_ChannelTile> {
  final GlobalKey<PopupMenuButtonState<dynamic>> _menuKey =
      GlobalKey<PopupMenuButtonState<dynamic>>(debugLabel: 'channel tile menu');

  /// The remote's Menu key or long-press Select opens the tile's menu from anywhere on the tile.
  ///
  /// Arrow keys stay plain tile-to-tile movement (the menu button sits inside
  /// the tile's bounds, so they never land on it, and stepping into it would
  /// cost every channel move a second press). Tab still reaches the button.
  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.contextMenu) {
      _menuKey.currentState?.showButtonMenu();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _handleKey,
      child: FocusableTile(
        borderRadius: 16,
        semanticLabel: widget.channel.name,
        onTap: () => launchChannelPlayer(context, widget.channel),
        onLongPress: () => _menuKey.currentState?.showButtonMenu(),
        child: TvCard(channel: widget.channel, menuKey: _menuKey),
      ),
    );
  }
}
