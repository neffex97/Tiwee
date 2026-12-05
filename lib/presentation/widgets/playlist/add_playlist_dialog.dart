import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/consts.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/data/datasources/iptv_remote_data_source.dart';
import 'package:tiwee/data/xtream_url.dart';
import 'package:tiwee/domain/entities/playlist_credentials.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';
import 'package:tiwee/domain/repositories/i_playlist_repository.dart';
import 'package:tiwee/gen/assets.gen.dart';

/// Opens the dialog to add an M3U/M3U8 playlist by URL or Xtream Codes login.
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
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _userAgentController = TextEditingController();
  final ExpansibleController _loginTileController = ExpansibleController();

  static const String _malformedUserInfoError =
      'The login in that address could not be read. Enter it in the Login fields instead.';

  PlaylistType _type = PlaylistType.m3u;
  bool _isAdult = false;
  bool _submitting = false;
  bool _obscurePassword = true;
  bool _loginExpanded = false;
  bool _advancedExpanded = false;
  // Origin a field's value was imported for from pasted userinfo. Non-null
  // means the value is still bound to that origin (never hand-edited).
  String? _usernameImportedOrigin;
  String? _passwordImportedOrigin;
  String? _urlError;
  String? _usernameError;
  String? _passwordError;
  String? _submitError;

  @override
  void dispose() {
    _nameController.dispose();
    _urlController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _userAgentController.dispose();
    _loginTileController.dispose();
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

  bool get _isHttpWithLogin {
    final startsHttp =
        _urlController.text.trim().toLowerCase().startsWith('http://');
    if (!startsHttp) return false;
    return _usernameController.text.trim().isNotEmpty ||
        _passwordController.text.isNotEmpty;
  }

  String? _originOf(Uri? uri) {
    if (uri == null || uri.host.isEmpty || uri.scheme.isEmpty) return null;
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'http' || scheme == 'https') {
      return uri.origin;
    }
    final portPart = uri.hasPort ? ':${uri.port}' : '';
    return '$scheme://${uri.host.toLowerCase()}$portPart';
  }

  String _stripMalformedUserInfo(String text) {
    final parsed = Uri.tryParse(text);
    if (parsed != null &&
        parsed.host.isNotEmpty &&
        parsed.userInfo.isNotEmpty) {
      return parsed.replace(userInfo: '').toString();
    }
    final schemeSep = text.indexOf('://');
    if (schemeSep == -1) return text;
    final authorityStart = schemeSep + 3;
    final authorityEnd = text.indexOf(RegExp('[/?#]'), authorityStart);
    final atIndex = text.indexOf('@', authorityStart);
    if (atIndex == -1 || (authorityEnd != -1 && atIndex > authorityEnd)) {
      return text;
    }
    return text.substring(0, authorityStart) + text.substring(atIndex + 1);
  }

  bool get _anyLoginImported =>
      _usernameImportedOrigin != null || _passwordImportedOrigin != null;

  /// Clears imported (never hand-edited) login fields; with [keepOrigin] only
  /// those bound to a different origin are cleared.
  void _clearImportedLogin({String? keepOrigin}) {
    if (_usernameImportedOrigin != null &&
        _usernameImportedOrigin != keepOrigin) {
      _usernameController.clear();
      _usernameImportedOrigin = null;
    }
    if (_passwordImportedOrigin != null &&
        _passwordImportedOrigin != keepOrigin) {
      _passwordController.clear();
      _passwordImportedOrigin = null;
    }
  }

  void _expandLoginTile() {
    _loginExpanded = true;
    if (_type == PlaylistType.m3u && !_loginTileController.isExpanded) {
      _loginTileController.expand();
    }
  }

  void _applyPastedCredentials(PlaylistCredentials? creds, String cleanedUrl) {
    final origin = _originOf(Uri.tryParse(cleanedUrl));

    // A field is replaceable when it is empty or still holds a value imported
    // from an earlier pasted address. Hand-typed values always win.
    final usernameReplaceable =
        _usernameController.text.isEmpty || _usernameImportedOrigin != null;
    final passwordReplaceable =
        _passwordController.text.isEmpty || _passwordImportedOrigin != null;

    if (usernameReplaceable) {
      _usernameController.text = creds?.username ?? '';
      _usernameImportedOrigin =
          creds == null || creds.username.isEmpty ? null : origin;
    }
    if (passwordReplaceable) {
      // A freshly imported secret must never appear in the clear just because
      // the user revealed an earlier one.
      _obscurePassword = true;
      _passwordController.text = creds?.password ?? '';
      _passwordImportedOrigin =
          creds == null || creds.password.isEmpty ? null : origin;
    }
  }

  void _onUrlChanged(String value) {
    final trimmed = value.trim();
    String? nextUrlError;

    try {
      final split = splitUserInfo(trimmed);
      if (split.url != trimmed) {
        _applyPastedCredentials(split.credentials, split.url);
        _urlController.value = TextEditingValue(
          text: split.url,
          selection: TextSelection.collapsed(offset: split.url.length),
        );
        _expandLoginTile();
      } else if (_anyLoginImported) {
        final newOrigin = _originOf(Uri.tryParse(trimmed));
        if (newOrigin != null) {
          _clearImportedLogin(keepOrigin: newOrigin);
        }
      }
    } on FormatException {
      final stripped = _stripMalformedUserInfo(trimmed);
      if (_anyLoginImported) {
        _clearImportedLogin();
      }
      _urlController.value = TextEditingValue(
        text: stripped,
        selection: TextSelection.collapsed(offset: stripped.length),
      );
      _expandLoginTile();
      nextUrlError = _malformedUserInfoError;
    }

    setState(() {
      _urlError = nextUrlError;
      _submitError = null;
    });
  }

  Future<void> _submit() async {
    final url = _urlController.text.trim();
    final urlError = _urlError == _malformedUserInfoError
        ? _malformedUserInfoError
        : _validateUrl(url);
    final username = _usernameController.text.trim();
    final password = _passwordController.text;

    String? usernameError;
    String? passwordError;

    if (_type == PlaylistType.xtream) {
      if (username.isEmpty) {
        usernameError = 'Enter your username.';
      }
      if (password.isEmpty) {
        passwordError = 'Enter your password.';
      }
    } else if (username.isEmpty && password.isNotEmpty) {
      usernameError = 'Enter the username too.';
      _loginExpanded = true;
      if (!_loginTileController.isExpanded) {
        _loginTileController.expand();
      }
    }

    if (urlError != null || usernameError != null || passwordError != null) {
      setState(() {
        _urlError = urlError;
        _usernameError = usernameError;
        _passwordError = passwordError;
        _submitError = null;
      });
      return;
    }

    final credentials = (username.isNotEmpty || password.isNotEmpty)
        ? PlaylistCredentials(username: username, password: password)
        : null;
    final trimmedUa = _userAgentController.text.trim();
    final userAgent = trimmedUa.isEmpty ? null : trimmedUa;

    setState(() {
      _submitting = true;
      _urlError = null;
      _usernameError = null;
      _passwordError = null;
      _submitError = null;
    });

    try {
      await ref.read(playlistsProvider.notifier).add(
            name: _nameController.text,
            url: url,
            isAdult: _isAdult,
            type: _type,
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
          _submitError = 'Could not add this playlist right now.';
        });
      }
    }
  }

  Widget _buildUsernameField() {
    return TextField(
      key: const Key('add-playlist-username-field'),
      controller: _usernameController,
      enabled: !_submitting,
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: TextInputAction.next,
      onChanged: (_) {
        setState(() {
          _usernameImportedOrigin = null;
          if (_urlError == _malformedUserInfoError) _urlError = null;
          _usernameError = null;
          _submitError = null;
        });
      },
      decoration: InputDecoration(
        labelText: 'Username',
        errorText: _usernameError,
        errorMaxLines: 2,
      ),
    );
  }

  Widget _buildPasswordField() {
    return TextField(
      key: const Key('add-playlist-password-field'),
      controller: _passwordController,
      enabled: !_submitting,
      obscureText: _obscurePassword,
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: TextInputAction.next,
      onChanged: (_) {
        setState(() {
          _passwordImportedOrigin = null;
          if (_urlError == _malformedUserInfoError) _urlError = null;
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
              : () => setState(() => _obscurePassword = !_obscurePassword),
          tooltip: _obscurePassword ? 'Show password' : 'Hide password',
          icon: Icon(
            _obscurePassword
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isXtream = _type == PlaylistType.xtream;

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
              SegmentedButton<PlaylistType>(
                key: const Key('add-playlist-mode'),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment<PlaylistType>(
                    value: PlaylistType.m3u,
                    label: Text('M3U URL'),
                  ),
                  ButtonSegment<PlaylistType>(
                    value: PlaylistType.xtream,
                    label: Text('Xtream Codes'),
                  ),
                ],
                selected: <PlaylistType>{_type},
                onSelectionChanged: _submitting
                    ? null
                    : (selection) {
                        setState(() {
                          _type = selection.first;
                          _urlError = null;
                          _usernameError = null;
                          _passwordError = null;
                          _submitError = null;
                        });
                      },
              ),
              const SizedBox(height: 12),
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
                textInputAction:
                    isXtream ? TextInputAction.next : TextInputAction.done,
                onChanged: _onUrlChanged,
                onSubmitted: (_) {
                  if (!isXtream && !_submitting) {
                    _submit();
                  }
                },
                decoration: InputDecoration(
                  labelText: isXtream ? 'Server address' : 'Playlist URL',
                  hintText: isXtream
                      ? 'http://host:8080'
                      : 'https://example.com/list.m3u',
                  errorText: _urlError,
                  errorMaxLines: 2,
                ),
              ),
              if (isXtream) ...[
                const SizedBox(height: 12),
                _buildUsernameField(),
                const SizedBox(height: 12),
                _buildPasswordField(),
              ] else ...[
                const SizedBox(height: 4),
                ExpansionTile(
                  controller: _loginTileController,
                  initiallyExpanded: _loginExpanded,
                  onExpansionChanged: (expanded) => _loginExpanded = expanded,
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: 8),
                  title: const Text('Login (optional)'),
                  children: [
                    _buildUsernameField(),
                    const SizedBox(height: 12),
                    _buildPasswordField(),
                  ],
                ),
              ],
              if (_isHttpWithLogin) ...[
                const SizedBox(height: 6),
                const Text(
                  'This login will be sent without encryption.',
                  key: Key('add-playlist-insecure-note'),
                  style: TextStyle(
                    color: Colors.amberAccent,
                    fontSize: 12,
                  ),
                ),
              ],
              const SizedBox(height: 4),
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
              ExpansionTile(
                initiallyExpanded: _advancedExpanded,
                onExpansionChanged: (expanded) => _advancedExpanded = expanded,
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 8),
                title: const Text('Advanced'),
                children: [
                  TextField(
                    key: const Key('add-playlist-useragent-field'),
                    controller: _userAgentController,
                    enabled: !_submitting,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) {
                      if (!_submitting) {
                        _submit();
                      }
                    },
                    decoration: const InputDecoration(
                      labelText: 'User-Agent',
                      hintText: 'VLC/3.0.20',
                    ),
                  ),
                ],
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
