import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/presentation/shell/app_menu.dart';
import 'package:tiwee/presentation/widgets/channel_list_page.dart';

/// The channels the user starred.
class SavedChannelsPage extends ConsumerWidget {
  const SavedChannelsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ChannelListPage(
      title: 'Saved shows',
      current: AppMenuItem.saved,
      channels: ref.watch(favouriteChannelsProvider),
      canClear: ref.watch(favouritesProvider).isNotEmpty,
      clearQuestion: 'Remove all saved channels?',
      onClear: () => ref.read(favouritesProvider.notifier).clear(),
      emptyIcon: Icons.star_border_rounded,
      emptyTitle: 'Nothing saved yet',
      emptyHint: 'Tap the star on any channel to keep it here.',
    );
  }
}
