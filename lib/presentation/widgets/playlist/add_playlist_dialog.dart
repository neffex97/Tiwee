import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/consts.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/data/datasources/iptv_remote_data_source.dart';
import 'package:tiwee/domain/repositories/i_playlist_repository.dart';
import 'package:tiwee/gen/assets.gen.dart';

/// Opens the dialog to add an M3U/M3U8 playlist by URL.
Future<void> showAddPlaylistDialog(BuildContext context, WidgetRef ref) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _AddPlaylistDialog(),
  );
}

class _AddPlaylistDialog extends ConsumerStatefulWidget {
  const _AddPlaylistDialog();

  @override
  ConsumerState<_AddPlaylistDialog> createState() => _AddPlaylistDialogState();
}

class _AddPlaylistDialogState extends ConsumerState<_AddPlaylistDialog> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _urlController = TextEditingController();
  bool _isAdult = false;
  bool _submitting = false;
  String? _urlError;
  String? _submitError;

  @override
  void dispose() {
    _nameController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  String? _validateUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return 'Enter a playlist URL.';
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      return 'Enter an http or https URL with a valid host.';
    }
    return null;
  }

  Future<void> _submit() async {
    final url = _urlController.text.trim();
    final urlError = _validateUrl(url);
    if (urlError != null) {
      setState(() {
        _urlError = urlError;
        _submitError = null;
      });
      return;
    }

    setState(() {
      _submitting = true;
      _urlError = null;
      _submitError = null;
    });

    try {
      await ref.read(playlistsProvider.notifier).add(
            name: _nameController.text,
            url: url,
            isAdult: _isAdult,
          );
      if (mounted) {
        Navigator.of(context).pop();
      }
    } on PlaylistException catch (error) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _submitError = error.message;
        });
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _submitError = error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _submitError = 'Could not add this playlist right now.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_submitting,
      child: AlertDialog(
        backgroundColor: context.colors.card,
        title: const Text('Add playlist'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('add-playlist-name-field'),
                controller: _nameController,
                enabled: !_submitting,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Name (optional)',
                  hintText: 'My IPTV',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('add-playlist-url-field'),
                controller: _urlController,
                enabled: !_submitting,
                keyboardType: TextInputType.url,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.done,
                onChanged: (_) {
                  if (_urlError != null) {
                    setState(() => _urlError = null);
                  }
                },
                onSubmitted: (_) {
                  if (!_submitting) {
                    _submit();
                  }
                },
                decoration: InputDecoration(
                  labelText: 'Playlist URL',
                  hintText: 'https://example.com/list.m3u',
                  errorText: _urlError,
                  errorMaxLines: 2,
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _isAdult,
                onChanged: _submitting
                    ? null
                    : (value) => setState(() => _isAdult = value),
                title: const Text(
                  'Contains adult content',
                  style: TextStyle(color: Colors.white),
                ),
                activeThumbColor: kPurple,
              ),
              if (_submitError != null) ...[
                const SizedBox(height: 8),
                Text(
                  _submitError!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 13,
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _submitting ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _submitting ? null : _submit,
            style: FilledButton.styleFrom(backgroundColor: kPurple),
            child: _submitting
                ? SizedBox(
                    width: 24,
                    height: 24,
                    child: Assets.animation.loading.lottie(),
                  )
                : const Text('Add'),
          ),
        ],
      ),
    );
  }
}
