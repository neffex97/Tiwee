import 'dart:math' as math;

import 'package:animate_do/animate_do.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/consts.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/domain/entities/category_entity.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/domain/entities/playlist_entity.dart';
import 'package:tiwee/gen/assets.gen.dart';
import 'package:tiwee/presentation/screens/home/playlist_channels_page.dart';
import 'package:tiwee/presentation/screens/home/sorted_by_category_page.dart';
import 'package:tiwee/presentation/screens/home/sorted_by_country_page.dart';
import 'package:tiwee/presentation/shell/window_class.dart';
import 'package:tiwee/presentation/widgets/error_view.dart';
import 'package:tiwee/presentation/widgets/focusable_tile.dart';
import 'package:tiwee/presentation/widgets/home_page_widget/big_card_channel.dart';

/// The Home card grid: Live Tv, one card per imported playlist, then the
/// category cards. The header (top bar) belongs to the page around it.
class Menu extends ConsumerWidget {
  const Menu({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final channels = ref.watch(channelsProvider);
    final categories = ref.watch(categoriesProvider);
    final channelsByCategory = ref.watch(channelsByCategoryProvider);

    final size = MediaQuery.sizeOf(context);
    final isShort = size.height < 480;
    final verticalPadding = isShort ? 4.0 : 10.0;
    final topGap = isShort ? 4.0 : 30.0;
    final bottomGap = isShort ? 4.0 : 20.0;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    return Material(
      type: MaterialType.transparency,
      child: Padding(
        // No bottom padding here: it belongs to the grid's scroll padding, so
        // the viewport reaches the screen edge and cards scroll through it.
        padding: EdgeInsets.only(top: verticalPadding, left: 10, right: 10),
        child: Column(
          children: [
            SizedBox(height: topGap),
            Expanded(
              child: _MenuGrid(
                size: size,
                channels: channels,
                categories: categories,
                channelsByCategory: channelsByCategory,
                bottomPadding: verticalPadding + bottomGap + bottomInset,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuGrid extends ConsumerWidget {
  const _MenuGrid({
    required this.size,
    required this.channels,
    required this.categories,
    required this.channelsByCategory,
    required this.bottomPadding,
  });

  final Size size;
  final AsyncValue<List<ChannelEntity>> channels;
  final AsyncValue<List<CategoryEntity>> categories;
  final AsyncValue<Map<String, List<ChannelEntity>>> channelsByCategory;
  final double bottomPadding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlists = ref.watch(visiblePlaylistsProvider);

    final error =
        channels.error ?? categories.error ?? channelsByCategory.error;
    final isLoading = channels.isLoading ||
        categories.isLoading ||
        channelsByCategory.isLoading;
    if (error != null || isLoading) {
      return error != null
          ? CatalogErrorView(error: error)
          : Center(
              child: Assets.animation.loading.lottie(
                width: size.width / 4,
              ),
            );
    }

    final channelList = channels.value ?? const [];
    final categoryList = categories.value ?? const [];
    final categoryMap = channelsByCategory.value ?? const {};
    final categoryNames = {
      for (final category in categoryList) category.id: category.name,
    };

    final cards = _MenuCardConfig.defaults;
    // Each imported playlist gets its own card right after Live Tv; there is
    // no permanent "My playlists" card. Management lives in Settings.
    final entries = <_MenuEntry>[
      for (var index = 0; index < cards.length; index++) ...[
        _MenuEntry.category(cards[index]),
        if (index == 0)
          for (final playlist in playlists) _MenuEntry.playlist(playlist),
      ],
    ];

    final isCompact = windowClassOf(context) == WindowClass.compact;

    return RefreshIndicator(
      onRefresh: ref.read(catalogRefresherProvider).refreshQuietly,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final gridWidth = isCompact
              ? math.min<double>(constraints.maxWidth, 460)
              : constraints.maxWidth;
          final columns = isCompact ? 2 : math.max(1, (gridWidth / 220).ceil());
          final cellWidth = gridWidth / columns;
          final cellHeight = math.min(
            cellWidth,
            math.max<double>(constraints.maxHeight, 150),
          );
          final aspectRatio =
              cellWidth > 0 && cellHeight > 0 ? cellWidth / cellHeight : 1.0;

          final grid = GridView(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              childAspectRatio: aspectRatio,
            ),
            physics: const AlwaysScrollableScrollPhysics(),
            scrollCacheExtent: const ScrollCacheExtent.pixels(600),
            padding: EdgeInsets.only(bottom: bottomPadding),
            children: [
              for (final entry in entries)
                if (entry.playlist != null)
                  _PlaylistMenuCard(
                    key: ValueKey('menu-playlist-${entry.playlist!.id}'),
                    playlist: entry.playlist!,
                  )
                else
                  _MenuCard(
                    card: entry.card!,
                    allChannels: channelList,
                    categoryChannels:
                        categoryMap[entry.card!.categoryId] ?? const [],
                    displayName: entry.card!.categoryId == null
                        ? entry.card!.title
                        : categoryNames[entry.card!.categoryId] ??
                            entry.card!.title,
                  ),
            ],
          );

          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isCompact ? 460 : double.infinity,
              ),
              child: grid,
            ),
          );
        },
      ),
    );
  }
}

class _MenuEntry {
  const _MenuEntry.category(_MenuCardConfig this.card) : playlist = null;
  const _MenuEntry.playlist(Playlist this.playlist) : card = null;

  final _MenuCardConfig? card;
  final Playlist? playlist;
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({
    required this.card,
    required this.allChannels,
    required this.categoryChannels,
    required this.displayName,
  });

  final _MenuCardConfig card;
  final List<ChannelEntity> allChannels;
  final List<ChannelEntity> categoryChannels;
  final String displayName;

  @override
  Widget build(BuildContext context) {
    final isLive = card.categoryId == null;
    final channelsCount = isLive ? allChannels.length : categoryChannels.length;

    return FadeInUp(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: FocusableTile(
          borderRadius: kBigCardRadius,
          semanticLabel: displayName,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (context) => isLive
                  ? SortedByCountryPage(allChannelsCount: allChannels.length)
                  : SortedByCategoryPage(
                      categoryId: card.categoryId!,
                      categoryTitle: displayName,
                      preloadedChannels: categoryChannels,
                    ),
            ),
          ),
          child: BigCardChannels(
            channelsCount: channelsCount,
            icon: card.icon,
            text: displayName,
            isLiveCard: isLive,
            dotColor: card.dotColor,
          ),
        ),
      ),
    );
  }
}

/// Menu card for one imported playlist; opens that playlist's channels.
class _PlaylistMenuCard extends StatelessWidget {
  const _PlaylistMenuCard({required this.playlist, super.key});

  final Playlist playlist;

  @override
  Widget build(BuildContext context) {
    return FadeInUp(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: FocusableTile(
          borderRadius: kBigCardRadius,
          semanticLabel: playlist.name,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (context) => PlaylistChannelsPage(playlist: playlist),
            ),
          ),
          child: BigCardChannels(
            channelsCount: playlist.channelCount,
            icon: Assets.icons.entertainment,
            text: playlist.name,
          ),
        ),
      ),
    );
  }
}

class _MenuCardConfig {
  const _MenuCardConfig({
    required this.title,
    required this.icon,
    this.categoryId,
  });

  final String title;
  final SvgGenImage icon;
  final String? categoryId;

  /// Colour of the dot before the count. Computed, not stored: [defaults] is
  /// cached, so a field added to it stays null across a hot reload.
  Color get dotColor => switch (categoryId) {
        null => const Color(0xffB3C4EC),
        'movies' => Colors.white,
        'series' => const Color(0xffE0917B),
        _ => kPurple,
      };

  // Not const: the generated asset refs are getters, so the list is built
  // once at first use instead of being folded into a const literal.
  static final List<_MenuCardConfig> defaults = [
    _MenuCardConfig(title: 'Live Tv', icon: Assets.icons.tv),
    _MenuCardConfig(
      title: 'Movies',
      icon: Assets.icons.popcorn,
      categoryId: 'movies',
    ),
    _MenuCardConfig(
      title: 'Series',
      icon: Assets.icons.movie,
      categoryId: 'series',
    ),
    _MenuCardConfig(
      title: 'Animation',
      icon: Assets.icons.animation,
      categoryId: 'animation',
    ),
    _MenuCardConfig(
      title: 'Music',
      icon: Assets.icons.music,
      categoryId: 'music',
    ),
    _MenuCardConfig(
      title: 'Auto',
      icon: Assets.icons.auto,
      categoryId: 'auto',
    ),
    _MenuCardConfig(
      title: 'Sport',
      icon: Assets.icons.sport,
      categoryId: 'sports',
    ),
    _MenuCardConfig(
      title: 'News',
      icon: Assets.icons.news,
      categoryId: 'news',
    ),
    _MenuCardConfig(
      title: 'Cooking',
      icon: Assets.icons.cooking,
      categoryId: 'cooking',
    ),
    _MenuCardConfig(
      title: 'Kids',
      icon: Assets.icons.kids,
      categoryId: 'kids',
    ),
    _MenuCardConfig(
      title: 'Education',
      icon: Assets.icons.education,
      categoryId: 'education',
    ),
    _MenuCardConfig(
      title: 'Business',
      icon: Assets.icons.business,
      categoryId: 'business',
    ),
    _MenuCardConfig(
      title: 'Relaxation',
      icon: Assets.icons.relaxation,
      categoryId: 'relax',
    ),
    _MenuCardConfig(
      title: 'Entertainment',
      icon: Assets.icons.entertainment,
      categoryId: 'entertainment',
    ),
    _MenuCardConfig(
      title: 'Lifestyle',
      icon: Assets.icons.lifeStyle,
      categoryId: 'lifestyle',
    ),
    _MenuCardConfig(
      title: 'Science',
      icon: Assets.icons.science,
      categoryId: 'science',
    ),
    _MenuCardConfig(
      title: 'Comedy',
      icon: Assets.icons.comedy,
      categoryId: 'comedy',
    ),
    _MenuCardConfig(
      title: 'Family',
      icon: Assets.icons.family,
      categoryId: 'family',
    ),
    _MenuCardConfig(
      title: 'Shop',
      icon: Assets.icons.shop,
      categoryId: 'shop',
    ),
  ];
}
