import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/gen/assets.gen.dart';
import 'package:tiwee/presentation/shell/shell_menu_button.dart';
import 'package:tiwee/presentation/widgets/channel_grid.dart';
import 'package:tiwee/presentation/widgets/error_view.dart';

/// The channels the user starred.
class SavedChannelsPage extends ConsumerWidget {
  const SavedChannelsPage({this.embedded = false, super.key});

  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final savedAsync = ref.watch(favouriteChannelsProvider);
    final savedCount = ref.watch(favouritesProvider).length;

    final content = Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(embedded ? 16 : 4, 8, 4, 8),
          child: LayoutBuilder(
            builder: (context, constraints) => Row(
              children: [
                if (embedded)
                  const ShellMenuButton()
                else
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back),
                    color: Colors.white70,
                  ),
                const Expanded(
                  child: Text(
                    'Saved shows',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (savedCount > 0)
                  // Capped so large text on a narrow phone truncates the
                  // label instead of overflowing the header.
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * 0.4,
                    ),
                    child: TextButton(
                      onPressed: () => _confirmClear(context, ref),
                      child: const Text(
                        'Clear all',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 840),
              child: savedAsync.when(
                data: (channels) {
                  if (channels.isEmpty) {
                    return const _EmptyState();
                  }
                  return ChannelGrid(channels: channels);
                },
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

    if (embedded) {
      return Material(type: MaterialType.transparency, child: content);
    }

    return SafeArea(child: Scaffold(body: content));
  }

  Future<void> _confirmClear(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: context.colors.card,
        title: const Text('Remove all saved channels?'),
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

    if (confirmed ?? false) {
      ref.read(favouritesProvider.notifier).clear();
    }
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.star_border_rounded, color: Colors.white38, size: 56),
            SizedBox(height: 16),
            Text(
              'Nothing saved yet',
              style: TextStyle(color: Colors.white70, fontSize: 18),
            ),
            SizedBox(height: 8),
            Text(
              'Tap the star on any channel to keep it here.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white38),
            ),
          ],
        ),
      ),
    );
  }
}
