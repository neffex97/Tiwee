import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:tiwee/core/app_notices.dart';
import 'package:tiwee/core/consts.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/core/utils/show_snackbar.dart';
import 'package:tiwee/data/datasources/iptv_remote_data_source.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';
import 'package:tiwee/domain/repositories/i_playlist_repository.dart';
import 'package:tiwee/presentation/screens/home/playlist_channels_page.dart';
import 'package:tiwee/presentation/shell/shell_menu_button.dart';
import 'package:tiwee/presentation/widgets/focusable_tile.dart';
import 'package:tiwee/presentation/widgets/playlist/add_playlist_dialog.dart';
import 'package:tiwee/presentation/widgets/playlist/edit_login_dialog.dart';

enum _PlaylistRowAction { refresh, rename, editLogin, delete }

/// Lists the user's visible M3U playlists and lets them add, refresh, rename,
/// or remove entries.
class PlaylistsPage extends ConsumerWidget {
  const PlaylistsPage({this.embedded = false, super.key});

  final bool embedded;

  String _friendlyError(Object error, {required String fallback}) {
    if (error is PlaylistException) return error.message;
    if (error is ApiException) return error.message;
    return fallback;
  }

  /// Only the playlist's name: its URL and the error text can carry
  /// credentials and must never reach a notice.
  AppNotice _refreshFailedNotice(Playlist playlist) => AppNotice(
        id: 'refresh-${playlist.id}',
        title: 'Refresh failed',
        message: '${playlist.name} could not be refreshed',
      );

  Future<void> _refreshAll(
    BuildContext context,
    WidgetRef ref,
    List<Playlist> playlists,
  ) async {
    if (playlists.isEmpty) return;

    final notifier = ref.read(playlistsProvider.notifier);
    final notices = ref.read(appNoticesProvider.notifier);
    var failureCount = 0;
    String? singleErrorMessage;

    for (final playlist in playlists) {
      try {
        await notifier.refresh(playlist.id);
      } catch (error) {
        failureCount++;
        notices.post(_refreshFailedNotice(playlist));
        singleErrorMessage = _friendlyError(
          error,
          fallback: 'Could not refresh playlist.',
        );
      }
    }

    if (failureCount > 0 && context.mounted) {
      final message = failureCount == 1 && singleErrorMessage != null
          ? singleErrorMessage
          : 'Could not refresh all playlists.';
      ShowSnackBar(context: context, text: message).show();
    }
  }

  Future<void> _refreshOne(
    BuildContext context,
    WidgetRef ref,
    Playlist playlist,
  ) async {
    final notices = ref.read(appNoticesProvider.notifier);
    try {
      await ref.read(playlistsProvider.notifier).refresh(playlist.id);
    } catch (error) {
      notices.post(_refreshFailedNotice(playlist));
      if (context.mounted) {
        ShowSnackBar(
          context: context,
          text: _friendlyError(error, fallback: 'Could not refresh playlist.'),
        ).show();
      }
    }
  }

  Future<void> _renamePlaylist(
    BuildContext context,
    WidgetRef ref,
    Playlist playlist,
  ) async {
    final newName = await showDialog<String>(
      context: context,
      builder: (_) => _RenamePlaylistDialog(initialName: playlist.name),
    );
    if (newName == null) return;

    try {
      await ref.read(playlistsProvider.notifier).rename(playlist.id, newName);
    } catch (error) {
      if (context.mounted) {
        ShowSnackBar(
          context: context,
          text: _friendlyError(error, fallback: 'Could not rename playlist.'),
        ).show();
      }
    }
  }

  Future<void> _deletePlaylist(
    BuildContext context,
    WidgetRef ref,
    Playlist playlist,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: context.colors.card,
        title: Text('Delete "${playlist.name}"?'),
        content: const Text(
          'This removes the playlist and its cached channels.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (!(confirmed ?? false)) return;

    try {
      await ref.read(playlistsProvider.notifier).remove(playlist.id);
    } catch (error) {
      if (context.mounted) {
        ShowSnackBar(
          context: context,
          text: _friendlyError(error, fallback: 'Could not delete playlist.'),
        ).show();
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlists = ref.watch(visiblePlaylistsProvider);

    final content = Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(embedded ? 16 : 4, 8, 4, 8),
          child: Row(
            children: [
              if (embedded)
                const ShellMenuButton()
              else
                IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back),
                  color: Colors.white70,
                ),
              const Expanded(
                child: Text(
                  'My playlists',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => showAddPlaylistDialog(context, ref),
                icon: const Icon(Icons.add),
                color: Colors.white,
                tooltip: 'Add playlist',
              ),
            ],
          ),
        ),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 840),
              child: RefreshIndicator(
                onRefresh: () => _refreshAll(context, ref, playlists),
                child: playlists.isEmpty
                    ? _EmptyState(
                        onAdd: () => showAddPlaylistDialog(context, ref),
                      )
                    : ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        itemCount: playlists.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final playlist = playlists[index];
                          return _PlaylistCard(
                            playlist: playlist,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => PlaylistChannelsPage(
                                  playlist: playlist,
                                ),
                              ),
                            ),
                            onAction: (action) {
                              switch (action) {
                                case _PlaylistRowAction.refresh:
                                  _refreshOne(context, ref, playlist);
                                case _PlaylistRowAction.rename:
                                  _renamePlaylist(context, ref, playlist);
                                case _PlaylistRowAction.editLogin:
                                  showEditLoginDialog(context, ref, playlist);
                                case _PlaylistRowAction.delete:
                                  _deletePlaylist(context, ref, playlist);
                              }
                            },
                          );
                        },
                      ),
              ),
            ),
          ),
        ),
      ],
    );

    if (embedded) {
      return Material(type: MaterialType.transparency, child: content);
    }

    return SafeArea(child: Scaffold(body: content));
  }
}

class _PlaylistCard extends StatelessWidget {
  const _PlaylistCard({
    required this.playlist,
    required this.onTap,
    required this.onAction,
  });

  final Playlist playlist;
  final VoidCallback onTap;
  final ValueChanged<_PlaylistRowAction> onAction;

  String _channelCountLabel(int count) {
    final formatted = NumberFormat.decimalPattern().format(count);
    return count == 1 ? '$formatted channel' : '$formatted channels';
  }

  String _updatedLabel(DateTime? updatedAt) {
    if (updatedAt == null) return 'Not updated yet';
    return 'Updated ${DateFormat.yMMMd().add_Hm().format(updatedAt.toLocal())}';
  }

  @override
  Widget build(BuildContext context) {
    final host = playlist.host.isEmpty ? 'Unknown host' : playlist.host;
    final hostLine =
        playlist.type == PlaylistType.xtream ? '$host • Xtream' : host;
    final meta =
        '${_channelCountLabel(playlist.channelCount)} • ${_updatedLabel(playlist.updatedAt)}';

    return FocusableTile(
      borderRadius: 16,
      semanticLabel: playlist.name,
      onTap: onTap,
      child: Material(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              const Icon(
                Icons.playlist_play_rounded,
                color: kPurple,
                size: 30,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            playlist.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (playlist.isAdult) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.redAccent.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'Adult',
                              style: TextStyle(
                                color: Colors.redAccent,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            hostLine,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        if (playlist.hasCredentials) ...[
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.lock_outline,
                            size: 14,
                            color: Colors.white70,
                            semanticLabel: 'Login saved',
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<_PlaylistRowAction>(
                key: Key('playlist-menu-${playlist.id}'),
                icon: const Icon(Icons.more_vert, color: Colors.white70),
                color: context.colors.card,
                onSelected: onAction,
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: _PlaylistRowAction.refresh,
                    child: Text('Refresh'),
                  ),
                  PopupMenuItem(
                    value: _PlaylistRowAction.rename,
                    child: Text('Rename'),
                  ),
                  PopupMenuItem(
                    value: _PlaylistRowAction.editLogin,
                    child: Text('Edit login'),
                  ),
                  PopupMenuItem(
                    value: _PlaylistRowAction.delete,
                    child: Text('Delete'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.playlist_add_rounded,
                      color: Colors.white38,
                      size: 56,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'No playlists yet',
                      style: TextStyle(color: Colors.white70, fontSize: 18),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Add a playlist by pasting an M3U or M3U8 URL from your provider.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white38),
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: onAdd,
                      style: FilledButton.styleFrom(backgroundColor: kPurple),
                      icon: const Icon(Icons.add),
                      label: const Text('Add playlist'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RenamePlaylistDialog extends StatefulWidget {
  const _RenamePlaylistDialog({required this.initialName});

  final String initialName;

  @override
  State<_RenamePlaylistDialog> createState() => _RenamePlaylistDialogState();
}

class _RenamePlaylistDialogState extends State<_RenamePlaylistDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) return;
    Navigator.of(context).pop(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: context.colors.card,
      title: const Text('Rename playlist'),
      content: TextField(
        key: const Key('rename-playlist-field'),
        controller: _controller,
        autofocus: true,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _save(),
        decoration: const InputDecoration(labelText: 'Name'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          style: FilledButton.styleFrom(backgroundColor: kPurple),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
