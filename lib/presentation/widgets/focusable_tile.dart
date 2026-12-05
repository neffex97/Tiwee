import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shared keyboard/D-pad-aware interactive wrapper for tappable tiles and rows.
///
/// Tracks whether the user is currently navigating by keyboard/D-pad versus
/// pointer (mouse, touch, or stylus) so the focus outline and slight scale
/// appear only during key/D-pad navigation and disappear on any pointer down.
class FocusableTile extends StatefulWidget {
  const FocusableTile({
    required this.child,
    required this.onTap,
    this.borderRadius = 24,
    this.autofocus = false,
    this.semanticLabel,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double borderRadius;
  final bool autofocus;
  final String? semanticLabel;

  @override
  State<FocusableTile> createState() => _FocusableTileState();
}

class _FocusableTileState extends State<FocusableTile> {
  final _KeyboardModality _modality = _KeyboardModality.instance;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _modality.acquire();
  }

  @override
  void dispose() {
    _modality.release();
    super.dispose();
  }

  void _handleFocusChange(bool focused) {
    if (_focused != focused) {
      setState(() => _focused = focused);
    }
    if (focused && mounted) {
      unawaited(
        Scrollable.ensureVisible(
          context,
          alignment: 0.5,
          duration: const Duration(milliseconds: 150),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.semanticLabel,
      onTap: widget.onTap,
      child: FocusableActionDetector(
        enabled: enabled,
        autofocus: widget.autofocus,
        mouseCursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
        onFocusChange: _handleFocusChange,
        actions: enabled
            ? <Type, Action<Intent>>{
                ActivateIntent: CallbackAction<ActivateIntent>(
                  onInvoke: (_) {
                    widget.onTap?.call();
                    return null;
                  },
                ),
              }
            : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: widget.onTap,
          child: ValueListenableBuilder<bool>(
            valueListenable: _modality.keyboardActive,
            builder: (context, keyboardActive, child) {
              final highlighted = _focused && keyboardActive && enabled;
              return AnimatedScale(
                scale: highlighted ? 1.04 : 1.0,
                duration: const Duration(milliseconds: 120),
                child: Stack(
                  fit: StackFit.passthrough,
                  children: [
                    child!,
                    if (highlighted)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: DecoratedBox(
                            key: const Key('focusable-tile-highlight'),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(
                                widget.borderRadius,
                              ),
                              border: Border.all(
                                color: Colors.white,
                                width: 3,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Ref-counted global keyboard-vs-pointer modality tracker for [FocusableTile].
///
/// Registers hardware keyboard and global pointer routes only while at least
/// one [FocusableTile] is mounted, and unregisters cleanly when the last tile
/// disposes.
class _KeyboardModality {
  _KeyboardModality._();

  static final _KeyboardModality instance = _KeyboardModality._();

  final ValueNotifier<bool> keyboardActive = ValueNotifier<bool>(false);
  int _refs = 0;

  void acquire() {
    if (_refs == 0) {
      HardwareKeyboard.instance.addHandler(_handleKey);
      GestureBinding.instance.pointerRouter.addGlobalRoute(_handlePointer);
    }
    _refs++;
  }

  void release() {
    if (_refs <= 0) return;
    _refs--;
    if (_refs == 0) {
      HardwareKeyboard.instance.removeHandler(_handleKey);
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_handlePointer);
      keyboardActive.value = false;
    }
  }

  static final Set<LogicalKeyboardKey> _modifierKeys = <LogicalKeyboardKey>{
    LogicalKeyboardKey.shift,
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.shiftRight,
    LogicalKeyboardKey.control,
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.controlRight,
    LogicalKeyboardKey.alt,
    LogicalKeyboardKey.altLeft,
    LogicalKeyboardKey.altRight,
    LogicalKeyboardKey.meta,
    LogicalKeyboardKey.metaLeft,
    LogicalKeyboardKey.metaRight,
    LogicalKeyboardKey.capsLock,
    LogicalKeyboardKey.fn,
  };

  bool _handleKey(KeyEvent event) {
    if ((event is KeyDownEvent || event is KeyRepeatEvent) &&
        !_modifierKeys.contains(event.logicalKey)) {
      keyboardActive.value = true;
    }
    return false;
  }

  void _handlePointer(PointerEvent event) {
    if (event is PointerDownEvent) {
      keyboardActive.value = false;
    }
  }
}
