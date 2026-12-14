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
    this.onLongPress,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double borderRadius;
  final bool autofocus;
  final String? semanticLabel;

  /// Called on a pointer long press, or when Select/Enter is held for 500 ms;
  /// when set, a short Select press activates [onTap] when the key is RELEASED.
  final VoidCallback? onLongPress;

  @override
  State<FocusableTile> createState() => _FocusableTileState();
}

class _FocusableTileState extends State<FocusableTile> {
  final _KeyboardModality _modality = _KeyboardModality.instance;
  bool _focused = false;
  // Only handed to the detector when [FocusableTile.onLongPress] is set, so it
  // can tell the tile itself from a button nested inside it.
  final FocusNode _node = FocusNode(debugLabel: 'focusable tile');
  Timer? _holdTimer;
  PhysicalKeyboardKey? _downKey;
  bool _longFired = false;

  static final _activationKeys = <LogicalKeyboardKey>{
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.select,
    LogicalKeyboardKey.gameButtonA,
  };

  @override
  void initState() {
    super.initState();
    // Primary focus leaving the tile itself (even to a control nested in it,
    // which keeps the tile's subtree focus) ends any hold in progress.
    _node.addListener(_handlePrimaryFocusChange);
    _modality.acquire();
  }

  @override
  void dispose() {
    _reset();
    _node.dispose();
    _modality.release();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant FocusableTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((widget.onLongPress == null && oldWidget.onLongPress != null) ||
        (widget.onTap == null && oldWidget.onTap != null)) {
      _reset();
    }
  }

  void _handlePrimaryFocusChange() {
    if (!_node.hasPrimaryFocus) _reset();
  }

  void _reset() {
    _holdTimer?.cancel();
    _holdTimer = null;
    _downKey = null;
    _longFired = false;
  }

  void _handleFocusChange(bool focused) {
    if (_focused != focused) {
      setState(() => _focused = focused);
    }
    if (!focused) {
      _reset();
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

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    final enabled = widget.onTap != null && widget.onLongPress != null;
    if (!enabled) return KeyEventResult.ignored;
    // Keys pressed on a control nested in the tile (the channel menu button)
    // are that control's, not the tile's.
    if (!_node.hasPrimaryFocus) return KeyEventResult.ignored;

    final isActivationKey = _activationKeys.contains(event.logicalKey);
    if (!isActivationKey) return KeyEventResult.ignored;

    if (event is KeyDownEvent) {
      // The default activation shortcut is unmodified Enter/Select only; keep
      // Ctrl/Alt/Shift/Meta + Enter out of the tile, as before.
      final keyboard = HardwareKeyboard.instance;
      if (_downKey == null &&
          (keyboard.isControlPressed ||
              keyboard.isAltPressed ||
              keyboard.isShiftPressed ||
              keyboard.isMetaPressed)) {
        return KeyEventResult.ignored;
      }
      if (_downKey == null) {
        _downKey = event.physicalKey;
        _longFired = false;
        _holdTimer = Timer(const Duration(milliseconds: 500), () {
          // Focus may have moved to a control nested in the tile (Tab to the
          // menu button) while the key was down: then it is not a tile hold.
          if (_downKey != null && mounted && _node.hasPrimaryFocus) {
            _longFired = true;
            widget.onLongPress?.call();
          }
        });
      }
      // KeyDown while already holding the same or another activation key:
      // consume it but don't restart the timer.
      return KeyEventResult.handled;
    }

    if (event is KeyRepeatEvent) {
      // Consume repeats; some remotes send none.
      return KeyEventResult.handled;
    }

    if (event is KeyUpEvent) {
      if (event.physicalKey == _downKey) {
        _holdTimer?.cancel();
        final fire = !_longFired;
        _reset();
        if (fire) {
          widget.onTap?.call();
        }
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final hasLongPress = widget.onLongPress != null;

    final detector = FocusableActionDetector(
      enabled: enabled,
      focusNode: hasLongPress ? _node : null,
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
        onLongPress: hasLongPress ? widget.onLongPress : null,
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
                            border: Border.all(color: Colors.white, width: 3),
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
    );

    final semanticsChild = Semantics(
      button: true,
      enabled: enabled,
      label: widget.semanticLabel,
      onTap: widget.onTap,
      onLongPress: hasLongPress ? widget.onLongPress : null,
      child: detector,
    );

    if (hasLongPress) {
      return Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _handleKey,
        child: semanticsChild,
      );
    }

    return semanticsChild;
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
