import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/consts.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/core/utils/show_snackbar.dart';
import 'package:tiwee/data/datasources/iptv_remote_data_source.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';
import 'package:tiwee/domain/repositories/i_playlist_repository.dart';
import 'package:tiwee/gen/assets.gen.dart';
import 'package:tiwee/presentation/widgets/channel_grid.dart';

const String _ungroupedGroup = 'Ungrouped';

/// Displays the live channels of a single user [Playlist] with group chips and
/// synchronous name search.
class PlaylistChannelsPage extends ConsumerStatefulWidget {
  const PlaylistChannelsPage({required this.playlist, super.key});

  final Playlist playlist;

  @override
  ConsumerState<PlaylistChannelsPage> createState() =>
      _PlaylistChannelsPageState();
}

class _PlaylistChannelsPageState extends ConsumerState<PlaylistChannelsPage> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String? _selectedGroup;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<String> _sortedGroups(List<ChannelEntity> channels) {
    final groups = <String>{
      for (final channel in channels) ...channel.categories,
    }.toList()
      ..sort((a, b) {
        if (a == _ungroupedGroup && b != _ungroupedGroup) return 1;
        if (b == _ungroupedGroup && a != _ungroupedGroup) return -1;
        final lowerCompare = a.toLowerCase().compareTo(b.toLowerCase());
        return lowerCompare != 0 ? lowerCompare : a.compareTo(b);
      });
    return groups;
  }

  @override
  Widget build(BuildContext context) {
    // Checked synchronously so flipping the parental switch hides adult
    // channels immediately without flashing Riverpod's previous async value.
    final isVisible = ref.watch(playlistVisibleProvider(widget.playlist.id));
    if (!isVisible) {
      return const SafeArea(
        child: Scaffold(
          body: Column(
            children: [
              _Header(title: 'Playlist'),
              Expanded(
                child: _EmptyChannelsState(
                  message: 'This playlist is hidden by parental controls.',
                ),
              ),
            ],
          ),
        ),
      );
    }

    final title = ref.watch(
      visiblePlaylistsProvider.select((list) {
        for (final item in list) {
          if (item.id == widget.playlist.id) return item.name;
        }
        return widget.playlist.name;
      }),
    );

    final channelsAsync =
        ref.watch(playlistChannelsProvider(widget.playlist.id));

    return SafeArea(
      child: Scaffold(
        body: Column(
          children: [
            _Header(title: title),
            Expanded(
              child: channelsAsync.when(
                data: (channels) {
                  if (channels.isEmpty) {
                    return const _EmptyChannelsState();
                  }
                  return _buildLoadedBody(context, channels);
                },
                error: (error, _) => _PlaylistErrorView(
                  playlistId: widget.playlist.id,
                  error: error,
                ),
                loading: () => Center(
                  child: SizedBox(
                    width: 50,
                    child: Assets.animation.loading.lottie(width: 60),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadedBody(
    BuildContext context,
    List<ChannelEntity> channels,
  ) {
    final groups = _sortedGroups(channels);
    final activeGroup =
        _selectedGroup != null && groups.contains(_selectedGroup)
            ? _selectedGroup
            : null;
    final trimmedQuery = _query.trim();
    final lowerQuery = trimmedQuery.toLowerCase();

    final filtered = channels.where((channel) {
      if (activeGroup != null && !channel.categories.contains(activeGroup)) {
        return false;
      }
      if (lowerQuery.isNotEmpty && !channel.matches(lowerQuery)) {
        return false;
      }
      return true;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: TextField(
            key: const Key('playlist-channels-search'),
            controller: _searchController,
            textInputAction: TextInputAction.search,
            style: const TextStyle(color: Colors.white),
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: 'Search channels',
              hintStyle: const TextStyle(color: Colors.white38),
              prefixIcon: const Icon(Icons.search, color: Colors.white38),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close),
                      color: Colors.white38,
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                    ),
              filled: true,
              fillColor: context.colors.card,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: const Text('All'),
                  selected: activeGroup == null,
                  selectedColor: kPurple,
                  backgroundColor: context.colors.card,
                  labelStyle: const TextStyle(color: Colors.white),
                  onSelected: (_) => setState(() => _selectedGroup = null),
                ),
              ),
              for (final group in groups)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(group),
                    selected: activeGroup == group,
                    selectedColor: kPurple,
                    backgroundColor: context.colors.card,
                    labelStyle: const TextStyle(color: Colors.white),
                    onSelected: (_) => setState(() => _selectedGroup = group),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      trimmedQuery.isEmpty
                          ? 'No channels in this group'
                          : 'Nothing matches "$trimmedQuery"',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ),
                )
              : ChannelGrid(channels: filtered),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back),
            color: Colors.white70,
          ),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 21,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyChannelsState extends StatelessWidget {
  const _EmptyChannelsState({
    this.message = 'No live channels in this playlist',
  });

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.tv_off_rounded, color: Colors.white38, size: 56),
              const SizedBox(height: 16),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 18),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaylistErrorView extends ConsumerStatefulWidget {
  const _PlaylistErrorView({
    required this.playlistId,
    required this.error,
  });

  final String playlistId;
  final Object error;

  @override
  ConsumerState<_PlaylistErrorView> createState() => _PlaylistErrorViewState();
}

class _PlaylistErrorViewState extends ConsumerState<_PlaylistErrorView> {
  bool _retrying = false;

  String _friendlyError(Object error) {
    if (error is PlaylistException) return error.message;
    if (error is ApiException) return error.message;
    return 'Could not load playlist channels right now.';
  }

  Future<void> _retry() async {
    setState(() => _retrying = true);
    try {
      await ref.read(playlistsProvider.notifier).refresh(widget.playlistId);
    } catch (error) {
      if (mounted) {
        ShowSnackBar(context: context, text: _friendlyError(error)).show();
      }
    } finally {
      if (mounted) {
        setState(() => _retrying = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.cloud_off, color: Colors.white54, size: 56),
              const SizedBox(height: 16),
              Text(
                _friendlyError(widget.error),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 16),
              ),
              const SizedBox(height: 24),
              if (_retrying)
                SizedBox(
                  height: 48,
                  width: 60,
                  child: Assets.animation.loading.lottie(),
                )
              else
                FilledButton.icon(
                  onPressed: _retry,
                  style: FilledButton.styleFrom(backgroundColor: kPurple),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Try again'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
