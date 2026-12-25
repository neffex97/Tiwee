import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/presentation/widgets/focusable_tile.dart';
import 'package:tiwee/presentation/widgets/search_field_arrows.dart';

/// Lets the user choose a channel for a Multi-Screen pane. Null on Back.
Future<ChannelEntity?> showChannelPicker(BuildContext context) =>
    Navigator.of(context).push<ChannelEntity>(
      MaterialPageRoute<ChannelEntity>(
        fullscreenDialog: true,
        builder: (_) => const _ChannelPickerPage(),
      ),
    );

const String _allSource = 'all';
const String _savedSource = 'saved';

/// Lists one source at a time, read only through the providers that apply the
/// parental rules. The search text is local, so it never touches the search
/// on the All Channels screen.
class _ChannelPickerPage extends ConsumerStatefulWidget {
  const _ChannelPickerPage();

  @override
  ConsumerState<_ChannelPickerPage> createState() => _ChannelPickerPageState();
}

class _ChannelPickerPageState extends ConsumerState<_ChannelPickerPage> {
  /// [_allSource], [_savedSource] or a playlist id.
  String _source = _allSource;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final playlists = ref.watch(visiblePlaylistsProvider);
    final channels = switch (_source) {
      _allSource => ref.watch(channelsProvider),
      _savedSource => ref.watch(favouriteChannelsProvider),
      _ => ref.watch(playlistChannelsProvider(_source)),
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('Choose channel', style: TextStyle(fontSize: 18)),
        titleSpacing: 0,
        // In the title row, so that the keyboard never covers it, not even on
        // a phone in landscape, and a remote can go down to the channels
        // without opening the keyboard on the way.
        actions: [
          SizedBox(
            width: math.min(280, MediaQuery.sizeOf(context).width * 0.44),
            child: SearchFieldArrows(
              child: TextField(
                key: const Key('picker-search'),
                textInputAction: TextInputAction.search,
                onChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase()),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search',
                  isDense: true,
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: SafeArea(
        // One scroll view for the sources and the channels: with the keyboard
        // open there may be room for hardly anything.
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Row(
                  spacing: 8,
                  children: [
                    _chip(_allSource, 'All'),
                    _chip(_savedSource, 'Saved'),
                    for (final playlist in playlists)
                      _chip(playlist.id, playlist.name),
                  ],
                ),
              ),
            ),
            channels.when(
              loading: () => const _Message(CircularProgressIndicator()),
              // The error itself is not shown: it may carry a playlist URL.
              error: (_, _) => _error(),
              data: _list,
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String source, String label) => ChoiceChip(
    key: Key('picker-source-$source'),
    autofocus: source == _allSource,
    label: Text(label),
    selected: _source == source,
    onSelected: (_) => setState(() => _source = source),
  );

  Widget _list(List<ChannelEntity> all) {
    final shown = _query.isEmpty
        ? all
        : all.where((channel) => channel.matches(_query)).toList();
    if (shown.isEmpty) return const _Message(Text('No channels here'));

    return SliverList.builder(
      itemCount: shown.length,
      itemBuilder: (context, index) {
        final channel = shown[index];
        return Padding(
          // Room for the focus outline, which grows a little past the row.
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 2),
          child: FocusableTile(
            key: Key('picker-channel-${channel.id}'),
            borderRadius: 12,
            semanticLabel: channel.name,
            onTap: () => Navigator.of(context).pop(channel),
            child: Container(
              height: 48,
              alignment: AlignmentDirectional.centerStart,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                channel.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 16),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _error() {
    final isPlaylist = _source != _allSource && _source != _savedSource;
    return _Message(
      Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          Text(
            isPlaylist
                ? 'Could not load this playlist'
                : 'Could not load channels',
          ),
          FilledButton(
            onPressed: () {
              if (isPlaylist) {
                ref.invalidate(playlistChannelsProvider(_source));
              } else {
                ref.invalidate(channelsProvider);
              }
            },
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

/// Fills what is left of the page with a centered [child].
class _Message extends StatelessWidget {
  const _Message(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      SliverFillRemaining(hasScrollBody: false, child: Center(child: child));
}
