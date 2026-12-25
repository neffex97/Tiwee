import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/gen/assets.gen.dart';
import 'package:tiwee/presentation/shell/app_menu.dart';
import 'package:tiwee/presentation/widgets/app_top_bar.dart';
import 'package:tiwee/presentation/widgets/channel_grid.dart';
import 'package:tiwee/presentation/widgets/error_view.dart';

/// A page with a list of channels the user built up, such as Saved or Recent,
/// and a Clear all action that asks first.
class ChannelListPage extends StatelessWidget {
  const ChannelListPage({
    required this.title,
    required this.channels,
    required this.canClear,
    required this.clearQuestion,
    required this.onClear,
    required this.emptyIcon,
    required this.emptyTitle,
    required this.emptyHint,
    this.current,
    super.key,
  });

  final String title;
  final AsyncValue<List<ChannelEntity>> channels;
  final bool canClear;
  final String clearQuestion;
  final VoidCallback onClear;
  final IconData emptyIcon;
  final String emptyTitle;
  final String emptyHint;

  /// The drawer entry of this page, if it has one.
  final AppMenuItem? current;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      children: [
        AppTopBar(
          title: Text(title, style: kAppTopBarTitleStyle),
          current: current,
          actions: [
            if (canClear)
              AppTopBarAction(
                label: 'Clear all',
                icon: Icons.delete_sweep_outlined,
                onPressed: () => _confirmClear(context),
              ),
          ],
        ),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 840),
              child: channels.when(
                data: (channels) => channels.isEmpty
                    ? _EmptyState(
                        icon: emptyIcon,
                        title: emptyTitle,
                        hint: emptyHint,
                      )
                    : ChannelGrid(channels: channels),
                error: (error, stackTrace) => CatalogErrorView(error: error),
                loading: () => Center(
                  child: SizedBox(
                    width: 50,
                    child: Assets.animation.loading.lottie(width: 60),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );

    return Scaffold(body: SafeArea(child: content));
  }

  Future<void> _confirmClear(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: context.colors.card,
        title: Text(clearQuestion),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove all'),
          ),
        ],
      ),
    );

    if (confirmed ?? false) onClear();
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.hint,
  });

  final IconData icon;
  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white38, size: 56),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(color: Colors.white70, fontSize: 18),
            ),
            const SizedBox(height: 8),
            Text(
              hint,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white38),
            ),
          ],
        ),
      ),
    );
  }
}
