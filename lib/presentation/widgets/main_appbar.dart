import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:line_icons/line_icons.dart';
import 'package:tiwee/presentation/shell/shell_menu_button.dart';

class MainAppbar extends StatelessWidget {
  const MainAppbar({
    required this.widget,
    super.key,
  });

  final Widget widget;

  @override
  Widget build(BuildContext context) {
    final showMenuButton = ShellMenuButton.isShown(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Reserve space for the menu button when shown, the 50px logo, 5px
          // gap, and 16px VerticalDivider so narrow screens scale the
          // title/clock cleanly instead of wrapping into tall overflow columns
          // under large text scales.
          final reserved = 71 + (showMenuButton ? kMinInteractiveDimension : 0);
          final remaining =
              (constraints.maxWidth - reserved).clamp(0.0, double.infinity);
          return Row(
            children: [
              const ShellMenuButton(),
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
                child: const Icon(
                  LineIcons.play,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 5),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: remaining * 0.5),
                child: const FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: EdgeInsets.all(4),
                    child: Text(
                      'Tiwee',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
                child: LayoutBuilder(
                  builder: (context, widgetConstraints) => Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: math.max(widgetConstraints.maxWidth, 260),
                        ),
                        child: widget,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// [MainAppbar] as a floating [SliverAppBar]: it scrolls away with the content
/// and comes back on the first pull down, so short landscape windows give the
/// channels the whole height instead of a fixed header.
class MainSliverAppBar extends StatelessWidget {
  const MainSliverAppBar({required this.widget, super.key});

  final Widget widget;

  /// 50px logo plus the 10px vertical padding of [MainAppbar].
  static const double height = 70;

  @override
  Widget build(BuildContext context) {
    return SliverAppBar(
      primary: false,
      floating: true,
      snap: true,
      automaticallyImplyLeading: false,
      toolbarHeight: height,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      // Opaque so channels scrolling underneath do not show through the
      // floating bar.
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      flexibleSpace: MainAppbar(widget: widget),
    );
  }
}
