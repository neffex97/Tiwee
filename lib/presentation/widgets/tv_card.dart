import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/presentation/widgets/channel_logo.dart';

enum _TileAction { toggleSaved, copyName }

/// Grid tile for a channel: artwork, quality, name row, and a three-dot menu.
class TvCard extends ConsumerWidget {
  const TvCard({required this.channel, this.menuKey, super.key});

  final ChannelEntity channel;

  /// Lets the tile open the menu from a remote's Menu key.
  final GlobalKey<PopupMenuButtonState<dynamic>>? menuKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bestQuality = channel.streams?.isNotEmpty ?? false
        ? channel.streams!.first.quality
        : null;
    final isFavourite = ref.watch(isFavouriteProvider(channel.id));

    return Padding(
      padding: const EdgeInsets.all(6),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: context.colors.card,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ChannelLogo(channel: channel, borderRadius: 20),
                  if (bestQuality != null && bestQuality.isNotEmpty)
                    Positioned(
                      top: 4,
                      right: 4,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          child: Text(
                            bestQuality,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 9,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      channel.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  SizedBox(
                    key: ValueKey('tile-menu-${channel.id}'),
                    width: 32,
                    height: 32,
                    child: PopupMenuButton<_TileAction>(
                      key: menuKey,
                      tooltip: 'More options for ${channel.name}',
                      padding: EdgeInsets.zero,
                      icon: const Icon(
                        Icons.more_vert,
                        size: 18,
                        color: Colors.white54,
                      ),
                      onSelected: (action) async {
                        switch (action) {
                          case _TileAction.toggleSaved:
                            final added = ref
                                .read(favouritesProvider.notifier)
                                .toggle(channel.id);
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context)
                              ..clearSnackBars()
                              ..showSnackBar(
                                SnackBar(
                                  duration: const Duration(seconds: 2),
                                  content: Text(
                                    added
                                        ? '${channel.name} saved'
                                        : '${channel.name} removed from saved',
                                  ),
                                ),
                              );
                            break;
                          case _TileAction.copyName:
                            await Clipboard.setData(
                              ClipboardData(text: channel.name),
                            );
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context)
                              ..clearSnackBars()
                              ..showSnackBar(
                                const SnackBar(
                                  duration: Duration(seconds: 2),
                                  content: Text('Name copied'),
                                ),
                              );
                            break;
                        }
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: _TileAction.toggleSaved,
                          child: Text(
                            isFavourite ? 'Remove from saved' : 'Save',
                          ),
                        ),
                        const PopupMenuItem(
                          value: _TileAction.copyName,
                          child: Text('Copy name'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
