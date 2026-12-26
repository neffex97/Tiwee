import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/providers.dart';

/// Pull-to-refresh that keeps the saved list visible on failure.
class CatalogRefreshIndicator extends ConsumerWidget {
  const CatalogRefreshIndicator({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return RefreshIndicator(
      onRefresh: () async {
        final refresher = ref.read(catalogRefresherProvider);
        final updated = await refresher.refreshQuietly();
        if (updated || !context.mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'Could not refresh. Your saved channels are still here.',
              ),
            ),
          );
      },
      child: child,
    );
  }
}
