import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/presentation/widgets/channel_list_page.dart';

/// The channels watched last, newest first.
class RecentChannelsPage extends ConsumerWidget {
  const RecentChannelsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final channels = ref.watch(recentChannelsProvider);
    return ChannelListPage(
      title: 'Recent',
      channels: channels,
      // Not while the list looks empty: the button would give away that
      // parental control is hiding something.
      canClear: channels.value?.isNotEmpty ?? false,
      clearQuestion: 'Remove all recent channels?',
      onClear: () => ref.read(recentChannelIdsProvider.notifier).clear(),
      emptyIcon: Icons.history_rounded,
      emptyTitle: 'Nothing watched yet',
      emptyHint: 'The last $kMaxRecentChannels channels you watch appear here.',
    );
  }
}
