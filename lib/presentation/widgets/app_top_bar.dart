import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/app_notices.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/presentation/shell/app_drawer.dart';
import 'package:tiwee/presentation/shell/app_menu.dart';
import 'package:tiwee/presentation/shell/window_class.dart';
import 'package:tiwee/presentation/widgets/app_logo.dart';
import 'package:tiwee/presentation/widgets/app_menu_glyph.dart';

/// 50px logo plus the 10px vertical padding above and below it.
const double kAppTopBarHeight = 70;

/// Style for a plain text page title in [AppTopBar.title].
const TextStyle kAppTopBarTitleStyle = TextStyle(
  color: Colors.white,
  fontSize: 21,
  fontWeight: FontWeight.bold,
);

const double _horizontalPadding = 18;

const double _logoSize = 50;
const double _logoGap = 8;
const double _dividerWidth = 16;

/// Space between the bell and the menu button where there is room for it.
const double _buttonGap = 12;

const double _fixedWidth = _logoSize + _logoGap + _dividerWidth;

/// Below 600 wide the bar drops the app name and uses a smaller logo and
/// padding, so the page title has the room: in Roboto "Saved shows" next to
/// an action, the bell and the menu fits a 360 wide phone.
const double _compactHorizontalPadding = 12;
const double _compactLogoSize = 40;

/// The header shared by every page: logo, app name, the page [title], then
/// [actions], the notifications bell and the menu button that opens the
/// drawer. [current] marks the page's entry in that drawer.
///
/// Below 600 wide (compact windows) the app name is left out and only the
/// logo stands before the title. Page actions should be [AppTopBarAction]s,
/// which turn into icon buttons there.
///
/// Without [showBell] the page's own actions stand in the bell's place.
class AppTopBar extends ConsumerWidget {
  const AppTopBar({
    required this.title,
    this.current,
    this.actions = const [],
    this.showBell = true,
    super.key,
  });

  final Widget title;
  final AppMenuItem? current;
  final List<Widget> actions;
  final bool showBell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(
      height: kAppTopBarHeight,
      child: _TopBarContent(
        title: title,
        current: current,
        actions: actions,
        showBell: showBell,
      ),
    );
  }
}

/// [AppTopBar] as a floating [SliverAppBar]: it scrolls away with the content
/// and comes back on the first pull down, so short landscape windows give the
/// content the whole height instead of a fixed header.
class SliverAppTopBar extends ConsumerWidget {
  const SliverAppTopBar({
    required this.title,
    this.current,
    this.actions = const [],
    super.key,
  });

  final Widget title;
  final AppMenuItem? current;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SliverAppBar(
      primary: false,
      floating: true,
      snap: true,
      automaticallyImplyLeading: false,
      toolbarHeight: kAppTopBarHeight,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      // Opaque so content scrolling underneath does not show through the
      // floating bar.
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      flexibleSpace: _TopBarContent(
        title: title,
        current: current,
        actions: actions,
      ),
    );
  }
}

class _TopBarContent extends ConsumerWidget {
  const _TopBarContent({
    required this.title,
    required this.current,
    required this.actions,
    this.showBell = true,
  });

  final Widget title;
  final AppMenuItem? current;
  final List<Widget> actions;
  final bool showBell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasNotices = ref.watch(
      appNoticesProvider.select((notices) => notices.isNotEmpty),
    );
    final compact = windowClassOf(context) == WindowClass.compact;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? _compactHorizontalPadding : _horizontalPadding,
        vertical: 10,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // The name takes at most a share of what the logo, divider and the
          // two buttons leave, and scales down within it, so narrow windows
          // and large text scales shrink it instead of overflowing.
          final remaining =
              (constraints.maxWidth -
                      _fixedWidth -
                      kMinInteractiveDimension -
                      _buttonGap -
                      _logoSize)
                  .clamp(0.0, double.infinity);
          final logoSize = compact ? _compactLogoSize : _logoSize;
          return Row(
            children: [
              AppLogo(size: logoSize),
              if (!compact) ...[
                const SizedBox(width: _logoGap),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: remaining * 0.4),
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: EdgeInsets.all(4),
                      child: Text(
                        'Tiwee',
                        maxLines: 1,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          fontSize: 21,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(
                height: 34,
                child: VerticalDivider(
                  width: _dividerWidth,
                  color: Colors.white24,
                  thickness: 1,
                ),
              ),
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: DefaultTextStyle.merge(
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    child: title,
                  ),
                ),
              ),
              ...actions,
              if (showBell)
                IconButton(
                  key: const Key('top-bar-bell'),
                  tooltip: 'Notifications',
                  color: Colors.white,
                  onPressed: () => showNoticesPanel(context, ref),
                  icon: _Bell(hasNotices: hasNotices),
                ),
              if (!compact) const SizedBox(width: _buttonGap),
              IconButton(
                key: const Key('top-bar-menu'),
                tooltip: 'Menu',
                style: ButtonStyle(
                  fixedSize: WidgetStatePropertyAll(Size.square(logoSize)),
                  padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                  shape: const WidgetStatePropertyAll(CircleBorder()),
                  // The ring thickens on focus so a D-pad user can find it.
                  side: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.focused)
                        ? const BorderSide(color: Colors.white, width: 2)
                        : const BorderSide(color: Colors.white24),
                  ),
                ),
                onPressed: () => showAppDrawer(context, ref, current: current),
                icon: const AppMenuGlyph(),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// A solid bell, with an orange dot off its upper right while notices are
/// posted.
class _Bell extends StatelessWidget {
  const _Bell({required this.hasNotices});

  final bool hasNotices;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        const Icon(Icons.notifications_rounded),
        if (hasNotices)
          const Positioned(
            key: Key('top-bar-bell-dot'),
            top: -3,
            right: -4,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.orange,
                shape: BoxShape.circle,
              ),
              child: SizedBox.square(dimension: 7),
            ),
          ),
      ],
    );
  }
}

/// A page action for [AppTopBar.actions], such as Saved's Clear all.
///
/// From 600 wide it is a text button showing [label]. On compact windows it
/// is an icon button with [label] as its tooltip and semantics label, so the
/// page title keeps the room. Put it directly in the actions list: the text
/// button is [Flexible], so large text truncates the label instead of
/// overflowing the bar.
class AppTopBarAction extends StatelessWidget {
  const AppTopBarAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    super.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    if (windowClassOf(context) == WindowClass.compact) {
      return IconButton(
        tooltip: label,
        color: Colors.white,
        onPressed: onPressed,
        icon: Icon(icon),
      );
    }
    return Flexible(
      child: TextButton(
        onPressed: onPressed,
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}

/// Lists the posted notices in a dialog, each with a dismiss button, or says
/// `All caught up` when there are none.
Future<void> showNoticesPanel(BuildContext context, WidgetRef ref) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => Consumer(
      builder: (context, ref, _) {
        final notices = ref.watch(appNoticesProvider);
        return AlertDialog(
          backgroundColor: context.colors.card,
          title: const Text('Notifications'),
          content: SizedBox(
            width: 360,
            child: notices.isEmpty
                ? const Text('All caught up')
                : ListView(
                    shrinkWrap: true,
                    children: [
                      for (final notice in notices)
                        ListTile(
                          key: Key('notice-${notice.id}'),
                          contentPadding: EdgeInsets.zero,
                          title: Text(notice.title),
                          subtitle: Text(notice.message),
                          trailing: IconButton(
                            key: Key('notice-dismiss-${notice.id}'),
                            tooltip: 'Dismiss',
                            icon: const Icon(Icons.close),
                            onPressed: () => ref
                                .read(appNoticesProvider.notifier)
                                .dismiss(notice.id),
                          ),
                        ),
                    ],
                  ),
          ),
          actions: [
            TextButton(
              autofocus: true,
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    ),
  );
}
