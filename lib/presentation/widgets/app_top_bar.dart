import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:line_icons/line_icons.dart';
import 'package:tiwee/core/app_notices.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/presentation/shell/app_drawer.dart';
import 'package:tiwee/presentation/shell/app_menu.dart';

/// 50px logo plus the 10px vertical padding above and below it.
const double kAppTopBarHeight = 70;

/// Style for a plain text page title in [AppTopBar.title].
const TextStyle kAppTopBarTitleStyle = TextStyle(
  color: Colors.white,
  fontSize: 21,
  fontWeight: FontWeight.bold,
);

const double _horizontalPadding = 18;

/// Logo, 5px gap and the 16px divider.
const double _fixedWidth = 50 + 5 + 16;

/// The header shared by every page: logo, app name, the page [title], then
/// [actions], the notifications bell and the menu button that opens the
/// drawer. [current] marks the page's entry in that drawer.
class AppTopBar extends ConsumerWidget {
  const AppTopBar({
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
    return SizedBox(
      height: kAppTopBarHeight,
      child: _TopBarContent(title: title, current: current, actions: actions),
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
  });

  final Widget title;
  final AppMenuItem? current;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasNotices = ref.watch(
      appNoticesProvider.select((notices) => notices.isNotEmpty),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: _horizontalPadding,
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
                      2 * kMinInteractiveDimension)
                  .clamp(0.0, double.infinity);
          return Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xff6A359C), Color(0xff9969C7)],
                  ),
                ),
                child: const Icon(LineIcons.play, color: Colors.white),
              ),
              const SizedBox(width: 5),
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
              const SizedBox(
                height: 35,
                child: VerticalDivider(color: Colors.grey, thickness: 1),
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
              IconButton(
                key: const Key('top-bar-bell'),
                tooltip: 'Notifications',
                color: Colors.white,
                onPressed: () => showNoticesPanel(context, ref),
                icon: Badge(
                  key: hasNotices ? const Key('top-bar-bell-dot') : null,
                  isLabelVisible: hasNotices,
                  smallSize: 9,
                  backgroundColor: Colors.redAccent,
                  child: const Icon(Icons.notifications_none),
                ),
              ),
              IconButton.filled(
                key: const Key('top-bar-menu'),
                tooltip: 'Menu',
                style: IconButton.styleFrom(
                  shape: const CircleBorder(),
                  backgroundColor: context.colors.card,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => showAppDrawer(context, ref, current: current),
                icon: const Icon(Icons.apps),
              ),
            ],
          );
        },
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
