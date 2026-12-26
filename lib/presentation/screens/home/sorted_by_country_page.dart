import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/domain/entities/country_entity.dart';
import 'package:tiwee/gen/assets.gen.dart';
import 'package:tiwee/presentation/screens/home/all_channels_page.dart';
import 'package:tiwee/presentation/screens/home/country_channels.dart';
import 'package:tiwee/presentation/screens/home/saved_channels_page.dart';
import 'package:tiwee/presentation/widgets/app_top_bar.dart';
import 'package:tiwee/presentation/widgets/error_view.dart';
import 'package:tiwee/presentation/widgets/focusable_tile.dart';
import 'package:tiwee/presentation/widgets/live_tv/country_search.dart';
import 'package:tiwee/presentation/widgets/live_tv/flag_strip.dart';
import 'package:tiwee/presentation/widgets/live_tv/live_tv_glyphs.dart';
import 'package:tiwee/presentation/widgets/sorted_by_category_widget/fav_all_card.dart';

enum _CountryOrder {
  channels('Most channels'),
  name('Name A–Z');

  const _CountryOrder(this.label);

  final String label;
}

/// Live TV: one row of round flags to choose a country from.
///
/// The purple tab, or a tap on the big flag, opens the country's channels.
/// [allChannelsCount] is the number on the All pill.
class SortedByCountryPage extends ConsumerStatefulWidget {
  const SortedByCountryPage({required this.allChannelsCount, super.key});

  final int allChannelsCount;

  @override
  ConsumerState<SortedByCountryPage> createState() =>
      _SortedByCountryPageState();
}

class _SortedByCountryPageState extends ConsumerState<SortedByCountryPage> {
  _CountryOrder _order = _CountryOrder.channels;

  /// Null until the user chooses one: then it is the biggest country.
  String? _selectedCode;

  @override
  Widget build(BuildContext context) {
    final countries = ref.watch(countriesProvider);
    final channelsByCountry = ref.watch(channelsByCountryProvider);

    final missing = !countries.hasValue || !channelsByCountry.hasValue;
    if (missing && (countries.hasError || channelsByCountry.hasError)) {
      return Scaffold(
        body: SafeArea(
          child: CatalogErrorView(
            error: countries.error ?? channelsByCountry.error,
          ),
        ),
      );
    }

    if (missing) {
      return Scaffold(
        body: Center(child: Assets.animation.loading.lottie(width: 60)),
      );
    }

    final biggestFirst = _buildEntries(
      channelsByCountry.value ?? const {},
      countries.value ?? const [],
    );
    final entries = switch (_order) {
      _CountryOrder.channels => centerOut(biggestFirst),
      _CountryOrder.name => [...biggestFirst]..sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      ),
    };
    // The chosen country can be gone after a refresh.
    final selected = biggestFirst.isEmpty
        ? null
        : biggestFirst.firstWhere(
            (entry) => entry.code == _selectedCode,
            orElse: () => biggestFirst.first,
          );

    return Scaffold(
      body: DecoratedBox(
        // Darker towards both sides, like the flags.
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Colors.black54,
              Colors.transparent,
              Colors.transparent,
              Colors.black54,
            ],
            stops: [0, 0.22, 0.78, 1],
          ),
        ),
        // The tab at the bottom grows out of the edge of the screen.
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              AppTopBar(
                title: const _LiveTvTitle(),
                showBell: false,
                actions: [
                  IconButton(
                    key: const Key('live-tv-search'),
                    tooltip: 'Find a country',
                    onPressed: selected == null
                        ? null
                        : () => unawaited(_search(biggestFirst)),
                    icon: const LiveTvIcon(LiveTvGlyph.search),
                  ),
                  _SortButton(
                    order: _order,
                    onSelected: (order) => setState(() => _order = order),
                  ),
                ],
              ),
              Expanded(
                child: selected == null
                    ? const Center(
                        child: Text(
                          'No countries available',
                          style: TextStyle(color: Colors.white70),
                        ),
                      )
                    : _CountryChooser(
                        entries: entries,
                        selected: selected,
                        onSelected: (code) =>
                            setState(() => _selectedCode = code),
                        onOpen: () => _open(selected),
                      ),
              ),
              _BottomBar(
                favouritesCount: ref.watch(favouritesProvider).length,
                allChannelsCount: widget.allChannelsCount,
                selected: selected,
                onOpen: _open,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _search(List<FlagEntry> countries) async {
    final code = await showCountrySearch(context, countries);
    if (code != null && mounted) setState(() => _selectedCode = code);
  }

  void _open(FlagEntry country) => _push(
    context,
    CountryChannels(countryCode: country.code, countryName: country.name),
  );

  /// Countries that actually have channels, most channels first.
  List<FlagEntry> _buildEntries(
    Map<String, List<ChannelEntity>> channelsByCountry,
    List<CountryEntity> countries,
  ) {
    final names = {
      for (final country in countries) country.code.toUpperCase(): country.name,
    };

    return [
      for (final MapEntry(:key, value: channels) in channelsByCountry.entries)
        if (channels.isNotEmpty)
          FlagEntry(
            code: key.toUpperCase(),
            name: names[key.toUpperCase()] ?? key.toUpperCase(),
            count: channels.length,
          ),
    ]..sort((a, b) {
      final byCount = b.count.compareTo(a.count);
      return byCount != 0 ? byCount : a.name.compareTo(b.name);
    });
  }
}

void _push(BuildContext context, Widget page) => unawaited(
  Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page)),
);

/// The red "Live" pill and the word "TV". It scales down rather than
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
              borderRadius: BorderRadius.circular(7),
              color: const Color(0xffd9504c),
            ),
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 1, horizontal: 7),
              child: Text(
                'Live',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          const Text(
            'TV',
            maxLines: 1,
            style: TextStyle(fontSize: 20, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

class _SortButton extends StatelessWidget {
  const _SortButton({required this.order, required this.onSelected});

  final _CountryOrder order;
  final ValueChanged<_CountryOrder> onSelected;

  @override
  Widget build(BuildContext context) => PopupMenuButton<_CountryOrder>(
    key: const Key('live-tv-sort'),
    tooltip: 'Sort countries',
    color: context.colors.card,
    position: PopupMenuPosition.under,
    initialValue: order,
    onSelected: onSelected,
    itemBuilder: (context) => [
      for (final value in _CountryOrder.values)
        CheckedPopupMenuItem(
          value: value,
          checked: value == order,
          child: Text(value.label),
        ),
    ],
    icon: const LiveTvIcon(LiveTvGlyph.sort),
  );
}

/// The flags, with the name and the channel count of the big one under it.
class _CountryChooser extends StatelessWidget {
  const _CountryChooser({
    required this.entries,
    required this.selected,
    required this.onSelected,
    required this.onOpen,
  });

  final List<FlagEntry> entries;
  final FlagEntry selected;
  final ValueChanged<String> onSelected;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    // It only scrolls where large text makes it too tall for the window.
    builder: (context, constraints) => SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: constraints.maxHeight),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FlagStrip(
              entries: entries,
              selectedIndex: entries.indexOf(selected),
              onSelected: (index) => onSelected(entries[index].code),
              onOpen: onOpen,
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                selected.name,
                key: const Key('live-tv-country'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  height: 1.25,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              channelCountLabel(selected.count),
              maxLines: 1,
              style: const TextStyle(color: Colors.white54, fontSize: 16),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Fav and All in the corners and, between them, the purple tab that opens
/// the [selected] country.
class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.favouritesCount,
    required this.allChannelsCount,
    required this.selected,
    required this.onOpen,
  });

  final int favouritesCount;
  final int allChannelsCount;
  final FlagEntry? selected;
  final ValueChanged<FlagEntry> onOpen;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    final country = selected;

    Widget corner(AlignmentGeometry alignment, Widget pill) => Expanded(
      child: Padding(
        padding: EdgeInsets.only(bottom: 14 + inset * 0.5),
        child: Align(alignment: alignment, heightFactor: 1, child: pill),
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          corner(
            Alignment.bottomLeft,
            FavAllCard(
              key: const Key('live-tv-fav'),
              text: 'Fav',
              glyph: LiveTvGlyph.tvStar,
              count: favouritesCount,
              onTap: () => _push(context, const SavedChannelsPage()),
            ),
          ),
          const SizedBox(width: 10),
          if (country != null)
            FocusableTile(
              key: const Key('live-tv-go'),
              borderRadius: 20,
              semanticLabel: 'Open ${country.name} channels',
              onTap: () => onOpen(country),
              child: Container(
                width: 80,
                height: 54 + inset * 0.5,
                padding: EdgeInsets.only(bottom: inset * 0.5),
                decoration: const BoxDecoration(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                  gradient: LinearGradient(
                    colors: [Color(0xffb47ef7), Color(0xff9854f6)],
                  ),
                ),
                child: const Center(
                  child: LiveTvIcon(LiveTvGlyph.go, size: 28),
                ),
              ),
            ),
          const SizedBox(width: 10),
          corner(
            Alignment.bottomRight,
            FavAllCard(
              key: const Key('live-tv-all'),
              text: 'All',
              glyph: LiveTvGlyph.tvPlay,
              count: allChannelsCount,
              onTap: () => _push(context, const AllChannelsPage()),
            ),
          ),
        ],
      ),
    );
  }
}
