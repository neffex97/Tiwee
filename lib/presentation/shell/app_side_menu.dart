import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/presentation/shell/app_destination.dart';
import 'package:tiwee/presentation/shell/app_menu.dart';

/// Width of the side menu at rest, and of the slot the shell reserves for it.
const double kSideMenuCollapsedWidth = 72;

/// Width of the side menu while it shows labels, drawn over the content.
const double kSideMenuExpandedWidth = 256;

const Duration _kExpandDuration = Duration(milliseconds: 150);

/// Lets the shell tell the [AppSideMenu] that focus has just crossed into it
/// from the content (ArrowLeft at the content's left edge).
class AppSideMenuController {
  VoidCallback? _onEnteredFromContent;

  /// Call after focus was moved from the content into the menu. Moves it on
  /// to the entry that had it last, or the current destination's entry.
  ///
  /// Runs after the pending focus change has been applied; does nothing if
  /// focus did not end up inside the menu.
  void enteredFromContent() {
    scheduleMicrotask(() => _onEnteredFromContent?.call());
  }
}

/// Permanent, collapsible left menu for tablets, desktop windows and TV.
///
/// Collapsed it is a [kSideMenuCollapsedWidth] column of icons. It expands to
/// [kSideMenuExpandedWidth] with labels while a mouse hovers it, or while it
/// holds keyboard / D-pad focus ([FocusHighlightMode.traditional]). Touch
/// never expands it, so a tap on a tablet does not leave a panel over the
/// content. The host lays it over a slot of the collapsed width, so expanding
/// never moves or resizes the page next to it.
class AppSideMenu extends ConsumerStatefulWidget {
  const AppSideMenu({required this.onItemTap, this.controller, super.key});

  /// Lets the host report that focus entered from the content.
  final AppSideMenuController? controller;

  /// Called with the chosen item; the host performs it.
  final ValueChanged<AppMenuItem> onItemTap;

  @override
  ConsumerState<AppSideMenu> createState() => _AppSideMenuState();
}

class _AppSideMenuState extends ConsumerState<AppSideMenu> {
  // Tab leaves the menu for the next part of the page instead of cycling
  // inside it. Arrow keys stop at the menu's edges; the shell sends Right
  // back to the content.
  final FocusScopeNode _scopeNode = FocusScopeNode(
    debugLabel: 'AppSideMenuScope',
    traversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
  );

  bool _hovered = false;
  bool _focusInside = false;

  /// The entry that had focus when focus last left the menu. Cleared when
  /// the destination changes, so the next visit starts at the new page.
  FocusNode? _lastEntry;
  bool _keyboardMode =
      FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

  bool get _expanded => _hovered || (_focusInside && _keyboardMode);

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addHighlightModeListener(_handleHighlightMode);
    widget.controller?._onEnteredFromContent = _handleEnteredFromContent;
  }

  @override
  void didUpdateWidget(AppSideMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._onEnteredFromContent = null;
      widget.controller?._onEnteredFromContent = _handleEnteredFromContent;
    }
  }

  @override
  void dispose() {
    widget.controller?._onEnteredFromContent = null;
    FocusManager.instance.removeHighlightModeListener(_handleHighlightMode);
    _scopeNode.dispose();
    super.dispose();
  }

  void _handleHighlightMode(FocusHighlightMode mode) {
    final keyboard = mode == FocusHighlightMode.traditional;
    if (keyboard == _keyboardMode || !mounted) return;
    setState(() => _keyboardMode = keyboard);
  }

  void _handleFocusChange(bool focused) {
    if (focused == _focusInside) return;
    if (!focused) _lastEntry = _scopeNode.focusedChild;
    setState(() => _focusInside = focused);
  }

  /// Moves focus that just crossed into the menu with ArrowLeft to the entry
  /// that had it last (unless the destination changed since), or else to the
  /// current destination's entry.
  ///
  /// Left from the content would otherwise land on whichever entry is level
  /// with the focused card, often an action such as Add playlist. Only that
  /// crossing is redirected: Tab and Shift+Tab enter at the first and last
  /// entry and walk the menu in order, and focus given back after a dialog
  /// or page closes is already on the remembered entry.
  void _handleEnteredFromContent() {
    if (!mounted || !_scopeNode.hasFocus) return;
    final entries = _scopeNode.traversalDescendants.toList();
    final remembered = _lastEntry;
    final target = remembered != null && entries.contains(remembered)
        ? remembered
        : _currentDestinationEntry(entries);
    if (target == null || target.hasPrimaryFocus) return;
    target.requestFocus();
    final targetContext = target.context;
    if (targetContext != null) {
      unawaited(Scrollable.ensureVisible(targetContext));
    }
  }

  FocusNode? _currentDestinationEntry(List<FocusNode> entries) {
    final destination = ref.read(appDestinationProvider);
    final item = AppMenuItem.values.firstWhere(
      (item) => item.destination == destination,
    );
    final entryKey = Key('menu-item-${item.name}');
    for (final node in entries) {
      final tile = node.context?.findAncestorWidgetOfExactType<ListTile>();
      if (tile?.key == entryKey) return node;
    }
    return null;
  }

  void _handleHover(bool hovered) {
    if (hovered == _hovered) return;
    setState(() => _hovered = hovered);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AppDestination>(appDestinationProvider, (previous, next) {
      if (previous != next) _lastEntry = null;
    });
    final expanded = _expanded;
    final width = expanded ? kSideMenuExpandedWidth : kSideMenuCollapsedWidth;
    final background = context.colors.background;

    return TapRegion(
      // A mouse click does not leave keyboard mode, so without this a click
      // on the content would keep the panel open over it for as long as
      // focus stays in the menu.
      onTapOutside: (_) => _scopeNode.unfocus(),
      child: MouseRegion(
        onEnter: (event) {
          if (event.kind == PointerDeviceKind.mouse) _handleHover(true);
        },
        onExit: (_) => _handleHover(false),
        child: FocusScope.withExternalFocusNode(
          focusScopeNode: _scopeNode,
          onFocusChange: _handleFocusChange,
          child: AnimatedContainer(
            duration: _kExpandDuration,
            curve: Curves.easeOutCubic,
            width: width,
            clipBehavior: Clip.hardEdge,
            decoration: BoxDecoration(
              // Transparent at rest, like the old rail, so the page gradient
              // shows; opaque with a shadow while it covers the content.
              color: expanded ? background : background.withAlpha(0),
              boxShadow: expanded
                  ? const [BoxShadow(color: Colors.black54, blurRadius: 16)]
                  : const [],
            ),
            // The list is laid out at its final width and clipped while the
            // panel animates, so labels do not reflow mid-animation. The
            // widget tree is the same in both states: a rebuild must not
            // recreate the tiles, or the focused one would lose focus.
            child: OverflowBox(
              alignment: AlignmentDirectional.centerStart,
              minWidth: width,
              maxWidth: width,
              child: Material(
                type: MaterialType.transparency,
                child: AppMenuList(
                  expanded: expanded,
                  onItemTap: widget.onItemTap,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
