import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/consts.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/data/datasources/iptv_remote_data_source.dart';
import 'package:tiwee/domain/entities/playlist_credentials.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';
import 'package:tiwee/domain/repositories/i_playlist_repository.dart';
import 'package:tiwee/gen/assets.gen.dart';

/// Opens the dialog to view, update, or remove a playlist's saved login and
/// custom User-Agent.
Future<void> showEditLoginDialog(
  BuildContext context,
  WidgetRef ref,
  Playlist playlist,
) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _EditLoginDialog(playlist: playlist),
  );
}

class _EditLoginDialog extends ConsumerStatefulWidget {
  const _EditLoginDialog({required this.playlist});

  final Playlist playlist;

  @override
  ConsumerState<_EditLoginDialog> createState() => _EditLoginDialogState();
}

class _EditLoginDialogState extends ConsumerState<_EditLoginDialog> {
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  late final TextEditingController _userAgentController = TextEditingController(
    text: widget.playlist.userAgent ?? '',
  );

  bool _loading = true;
  bool _submitting = false;
  bool _obscurePassword = true;
  String? _usernameError;
  String? _passwordError;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    _loadCredentials();
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _userAgentController.dispose();
    super.dispose();
  }

  Future<void> _loadCredentials() async {
    try {
      final creds = await ref
          .read(playlistsProvider.notifier)
          .credentials(widget.playlist.id);
      if (!mounted) return;
      if (creds != null) {
        _usernameController.text = creds.username;
        _passwordController.text = creds.password;
      }
      setState(() {
        _loading = false;
      });
    } on PlaylistException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _submitError = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _submitError = 'Could not load the saved login.';
      });
    }
  }

  bool get _isHttpWithLogin {
    final startsHttp =
        widget.playlist.url.trim().toLowerCase().startsWith('http://');
    if (!startsHttp) return false;
    return _usernameController.text.trim().isNotEmpty ||
        _passwordController.text.isNotEmpty;
  }

  Future<void> _save() async {
    final username = _usernameController.text.trim();
    final password = _passwordController.text;

    String? usernameError;
    String? passwordError;
    String? submitError;

    if (widget.playlist.type == PlaylistType.xtream) {
      if (username.isEmpty) {
        usernameError = 'Enter your username.';
      }
      if (password.isEmpty) {
        passwordError = 'Enter your password.';
      }
    } else {
      if (username.isEmpty && password.isNotEmpty) {
        usernameError = 'Enter the username too.';
      } else if (username.isEmpty &&
          password.isEmpty &&
          widget.playlist.hasCredentials) {
        submitError = 'Use Remove login to delete the saved login.';
      }
    }

    if (usernameError != null ||
        passwordError != null ||
        submitError != null) {
      setState(() {
        _usernameError = usernameError;
        _passwordError = passwordError;
        _submitError = submitError;
      });
      return;
    }

    final credentials = username.isEmpty
        ? null
        : PlaylistCredentials(username: username, password: password);
    final trimmedUa = _userAgentController.text.trim();
    final userAgent = trimmedUa.isEmpty ? null : trimmedUa;

    setState(() {
      _submitting = true;
      _usernameError = null;
      _passwordError = null;
      _submitError = null;
    });

    try {
      await ref.read(playlistsProvider.notifier).updateAccess(
            widget.playlist.id,
            credentials: credentials,
            userAgent: userAgent,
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
          _submitError = 'Could not update this login right now.';
        });
      }
    }
  }

  Future<void> _removeLogin() async {
    setState(() {
      _submitting = true;
      _usernameError = null;
      _passwordError = null;
      _submitError = null;
    });

    try {
      await ref
          .read(playlistsProvider.notifier)
          .clearLogin(widget.playlist.id);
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
          _submitError = 'Could not remove this login right now.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final host = widget.playlist.host;
    final busy = _loading || _submitting;

    return PopScope(
      canPop: !_submitting,
      child: AlertDialog(
        backgroundColor: context.colors.card,
        title: const Text('Edit login'),
        content: _loading
            ? const SizedBox(
                height: 96,
                child: Center(child: CircularProgressIndicator()),
              )
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (host.isNotEmpty) ...[
                      Text(
                        host,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      key: const Key('edit-login-username-field'),
                      controller: _usernameController,
                      enabled: !_submitting,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.next,
                      onChanged: (_) {
                        setState(() {
                          _usernameError = null;
                          _submitError = null;
                        });
                      },
                      decoration: InputDecoration(
                        labelText: 'Username',
                        errorText: _usernameError,
                        errorMaxLines: 2,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('edit-login-password-field'),
                      controller: _passwordController,
                      enabled: !_submitting,
                      obscureText: _obscurePassword,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.next,
                      onChanged: (_) {
                        setState(() {
                          _passwordError = null;
                          _submitError = null;
                        });
                      },
                      decoration: InputDecoration(
                        labelText: 'Password',
                        errorText: _passwordError,
                        errorMaxLines: 2,
                        suffixIcon: IconButton(
                          onPressed: _submitting
                              ? null
                              : () => setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  ),
                          tooltip: _obscurePassword
                              ? 'Show password'
                              : 'Hide password',
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                    ),
                    if (_isHttpWithLogin) ...[
                      const SizedBox(height: 8),
                      const Text(
                        'This login will be sent without encryption.',
                        key: Key('edit-login-insecure-note'),
                        style: TextStyle(
                          color: Colors.amberAccent,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('edit-login-useragent-field'),
                      controller: _userAgentController,
                      enabled: !_submitting,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) {
                        if (!_submitting) {
                          _save();
                        }
                      },
                      decoration: const InputDecoration(
                        labelText: 'User-Agent',
                        hintText: 'VLC/3.0.20',
                      ),
                    ),
                    if (_submitError != null) ...[
                      const SizedBox(height: 12),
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
          if (widget.playlist.hasCredentials)
            TextButton(
              onPressed: busy ? null : _removeLogin,
              child: const Text('Remove login'),
            ),
          FilledButton(
            onPressed: busy ? null : _save,
            style: FilledButton.styleFrom(backgroundColor: kPurple),
            child: _submitting
                ? SizedBox(
                    width: 24,
                    height: 24,
                    child: Assets.animation.loading.lottie(),
                  )
                : const Text('Save'),
          ),
        ],
      ),
    );
  }
}
