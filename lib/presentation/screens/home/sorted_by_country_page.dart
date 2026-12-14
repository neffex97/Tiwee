import 'package:carousel_slider/carousel_slider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:tiwee/core/consts.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/domain/entities/country_entity.dart';
import 'package:tiwee/gen/assets.gen.dart';
import 'package:tiwee/presentation/screens/home/all_channels_page.dart';
import 'package:tiwee/presentation/screens/home/country_channels.dart';
import 'package:tiwee/presentation/screens/home/saved_channels_page.dart';
import 'package:tiwee/presentation/widgets/app_top_bar.dart';
import 'package:tiwee/presentation/widgets/channel_grid.dart';
import 'package:tiwee/presentation/widgets/error_view.dart';
import 'package:tiwee/presentation/widgets/focusable_tile.dart';
import 'package:tiwee/presentation/widgets/sorted_by_category_widget/fav_all_card.dart';

/// Index of the highlighted country in the carousel.
///
/// Auto-disposed so re-entering the screen starts at the first country instead
/// of pointing at a position from a previous visit.
class CurrentIndexNotifier extends Notifier<int> {
  @override
  int build() => 0;

  // ignore: use_setters_to_change_properties
  void set(int value) => state = value;
}

final currentIndexProvider =
    NotifierProvider.autoDispose<CurrentIndexNotifier, int>(
      CurrentIndexNotifier.new,
    );

class SortedByCountryPage extends ConsumerWidget {
  const SortedByCountryPage({required this.allChannelsCount, super.key});

  final int allChannelsCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final countries = ref.watch(countriesProvider);
    final channelsByCountry = ref.watch(channelsByCountryProvider);

    if (countries.hasError || channelsByCountry.hasError) {
      return Scaffold(
        body: SafeArea(
          child: CatalogErrorView(
            error: countries.error ?? channelsByCountry.error,
          ),
        ),
      );
    }

    if (countries.isLoading || channelsByCountry.isLoading) {
      return Scaffold(
        body: Center(child: Assets.animation.loading.lottie(width: 60)),
      );
    }

    final entries = _buildEntries(
      channelsByCountry.value ?? const {},
      countries.value ?? const [],
    );

    // Short (landscape) windows have no room for a fixed Fav/All row under the
    // channels: there it sticks to the top of the window while the channels
    // scroll beneath it, and everywhere else it stays at the bottom.
    final isShort = MediaQuery.sizeOf(context).height < _kShortWindowMaxHeight;
    final favAllRow = _FavAllRow(
      allChannelsCount: allChannelsCount,
      favouritesCount: ref.watch(favouritesProvider).length,
    );

    return Scaffold(
      // No padding around the scroll view: the top bar spans the window like
      // on every other page, and the content below it keeps its own 10px
      // side padding.
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: CustomScrollView(
                physics: const BouncingScrollPhysics(),
                scrollCacheExtent: const ScrollCacheExtent.pixels(600),
                slivers: [
                  const SliverAppTopBar(title: _LiveTvTitle()),
                  if (entries.isEmpty)
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Text(
                          'No countries available',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ),
                    )
                  else
                    _CountryBrowser(
                      entries: entries,
                      pinnedHeader: isShort ? favAllRow : null,
                    ),
                ],
              ),
            ),
            if (!isShort) Padding(padding: _kPageSidePadding, child: favAllRow),
          ],
        ),
      ),
    );
  }

  /// Countries that actually have channels, most channels first.
  List<_CountryEntry> _buildEntries(
    Map<String, List<ChannelEntity>> channelsByCountry,
    List<CountryEntity> countries,
  ) {
    final countryMeta = {
      for (final country in countries) country.code.toUpperCase(): country,
    };

    final entries = <_CountryEntry>[];
    for (final entry in channelsByCountry.entries) {
      if (entry.value.isEmpty) continue;

      final code = entry.key.toUpperCase();
      final meta = countryMeta[code];
      entries.add(
        _CountryEntry(
          code: code,
          name: meta?.name ?? code,
          flag: meta?.flag ?? flagFromCode(code),
          channels: entry.value,
        ),
      );
    }

    entries.sort((a, b) => b.channels.length.compareTo(a.channels.length));
    return entries;
  }
}

/// Window height below which the Live TV header scrolls away with the channels
/// and the Fav/All row moves to the top (same threshold the shell uses for its
/// short-window rules).
const double _kShortWindowMaxHeight = 480;

/// Side padding of the page content below the top bar.
const EdgeInsets _kPageSidePadding = EdgeInsets.symmetric(horizontal: 10);

/// 50px [FavAllCard] plus the 8px padding above and below it in [_FavAllRow].
const double _kFavAllRowExtent = 66;

/// Fixed-height pinned sliver header with an opaque background, so channels
/// scrolling underneath do not show through.
class _PinnedRowDelegate extends SliverPersistentHeaderDelegate {
  const _PinnedRowDelegate({
    required this.extent,
    required this.background,
    required this.child,
  });

  final double extent;
  final Color background;
  final Widget child;

  @override
  double get minExtent => extent;

  @override
  double get maxExtent => extent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return ColoredBox(color: background, child: child);
  }

  @override
  bool shouldRebuild(_PinnedRowDelegate oldDelegate) =>
      extent != oldDelegate.extent ||
      background != oldDelegate.background ||
      child != oldDelegate.child;
}

/// The red "Live" pill and the word "Tv". It scales down rather than
/// truncating, so large text on a narrow bar keeps both parts readable.
class _LiveTvTitle extends StatelessWidget {
  const _LiveTvTitle();

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              color: Colors.red,
            ),
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 1, horizontal: 7),
              child: Text(
                'Live',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          const Text(
            'Tv',
            maxLines: 1,
            style: TextStyle(fontSize: 20, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

class _FavAllRow extends StatelessWidget {
  const _FavAllRow({
    required this.allChannelsCount,
    required this.favouritesCount,
  });

  final int allChannelsCount;
  final int favouritesCount;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 8),
      child: Row(
        children: [
          Expanded(
            child: FavAllCard(
              text: 'Fav',
              icon: Icons.star,
              // Real count now; this used to advertise a hard-coded
              // 25 saved channels.
              count: favouritesCount,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (context) => const SavedChannelsPage(),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FavAllCard(
              text: 'All',
              icon: Icons.tv,
              count: allChannelsCount,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (context) => const AllChannelsPage(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Flag picker with the selected country's channels underneath, as slivers so
/// the whole thing scrolls under the floating app bar.
///
/// The channels are already grouped in memory, so showing them here costs
/// nothing and turns what used to be half a screen of empty space into the
/// actual content — pick a flag, see what is on, tap to watch.
class _CountryBrowser extends ConsumerStatefulWidget {
  const _CountryBrowser({required this.entries, this.pinnedHeader});

  final List<_CountryEntry> entries;

  /// Sticks to the top of the window while the channels scroll underneath it,
  /// used on short windows where there is no room for a fixed row below the
  /// list.
  final Widget? pinnedHeader;

  @override
  ConsumerState<_CountryBrowser> createState() => _CountryBrowserState();
}

class _CountryBrowserState extends ConsumerState<_CountryBrowser> {
  final CarouselSliderController _carouselController =
      CarouselSliderController();

  @override
  Widget build(BuildContext context) {
    // Clamped because the list can shrink under a stored index after a refresh.
    final currentIndex = ref
        .watch(currentIndexProvider)
        .clamp(0, widget.entries.length - 1);
    final selected = widget.entries[currentIndex];

    final header = Column(
      children: [
        // Name and count sit at full width. Rendering them inside a carousel
        // item gave them a ~68pt slot, which truncated every country to "Uni…"
        // and wrapped the count over three lines.
        Text(
          selected.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 112,
          width: double.infinity,
          child: CarouselSlider.builder(
            carouselController: _carouselController,
            itemCount: widget.entries.length,
            itemBuilder: (context, index, realIndex) {
              final isSelected = index == currentIndex;
              return FocusableTile(
                borderRadius: 16,
                semanticLabel: widget.entries[index].name,
                // Tapping a flag selects it rather than navigating, so the
                // grid below is the reward for browsing.
                onTap: () => _carouselController.animateToPage(index),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Only the flag shrinks when unselected: the count
                        // under it stays at a readable size.
                        AnimatedScale(
                          scale: isSelected ? 1 : 0.65,
                          duration: const Duration(milliseconds: 200),
                          child: Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isSelected
                                    ? Colors.white
                                    : Colors.transparent,
                                width: 2,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              widget.entries[index].flag,
                              style: const TextStyle(fontSize: 30),
                              textScaler: TextScaler.noScaling,
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          NumberFormat.decimalPattern().format(
                            widget.entries[index].channels.length,
                          ),
                          maxLines: 1,
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
            options: CarouselOptions(
              onPageChanged: (index, reason) =>
                  ref.read(currentIndexProvider.notifier).set(index),
              viewportFraction: 0.2,
              enlargeCenterPage: true,
              scrollPhysics: const BouncingScrollPhysics(),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                '${NumberFormat.decimalPattern().format(selected.channels.length)} channels',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.grey, fontSize: 15),
              ),
            ),
            FilledButton(
              key: const Key('live-tv-go'),
              style: FilledButton.styleFrom(
                backgroundColor: kPurple,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                minimumSize: const Size(64, 40),
              ),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (context) => CountryChannels(
                    countryCode: selected.code,
                    countryName: selected.name,
                  ),
                ),
              ),
              child: Tooltip(
                message: 'Open ${selected.name} channels',
                child: const Icon(Icons.arrow_forward_rounded),
              ),
            ),
          ],
        ),
      ],
    );

    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(padding: _kPageSidePadding, child: header),
        ),
        if (widget.pinnedHeader != null)
          SliverPersistentHeader(
            pinned: true,
            delegate: _PinnedRowDelegate(
              extent: _kFavAllRowExtent,
              background: Theme.of(context).scaffoldBackgroundColor,
              child: Padding(
                padding: _kPageSidePadding,
                child: widget.pinnedHeader,
              ),
            ),
          ),
        SliverPadding(
          padding: _kPageSidePadding,
          sliver: SliverChannelGrid(
            key: ValueKey(selected.code),
            channels: selected.channels,
          ),
        ),
      ],
    );
  }
}

class _CountryEntry {
  const _CountryEntry({
    required this.code,
    required this.name,
    required this.flag,
    required this.channels,
  });

  final String code;
  final String name;
  final String flag;
  final List<ChannelEntity> channels;
}

/// Builds a flag emoji from an ISO 3166-1 alpha-2 code.
String flagFromCode(String countryCode) {
  if (countryCode.length != 2) return '🏳️';

  const base = 0x1F1E6;
  const letterA = 0x41;
  final first = countryCode.codeUnitAt(0) - letterA + base;
  final second = countryCode.codeUnitAt(1) - letterA + base;
  if (first < base ||
      first > base + 25 ||
      second < base ||
      second > base + 25) {
    return '🏳️';
  }

  return String.fromCharCodes([first, second]);
}
