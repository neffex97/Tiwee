import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/presentation/widgets/focusable_tile.dart';
import 'package:tiwee/presentation/widgets/live_tv/flag_strip.dart';
import 'package:tiwee/presentation/widgets/search_field_arrows.dart';

/// Lets the user find a country by name. Gives its code, or null on Back.
Future<String?> showCountrySearch(
  BuildContext context,
  List<FlagEntry> countries,
) => Navigator.of(context).push<String>(
  MaterialPageRoute<String>(
    fullscreenDialog: true,
    builder: (_) => _CountrySearchPage(countries: countries),
  ),
);

class _CountrySearchPage extends StatefulWidget {
  const _CountrySearchPage({required this.countries});

  final List<FlagEntry> countries;

  @override
  State<_CountrySearchPage> createState() => _CountrySearchPageState();
}

class _CountrySearchPageState extends State<_CountrySearchPage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final query = _query.toLowerCase();
    final found = [
      for (final country in widget.countries)
        if (country.name.toLowerCase().contains(query)) country,
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: const Text('Find a country', style: TextStyle(fontSize: 18)),
        titleSpacing: 0,
        // In the title row, where the keyboard never covers it, not even on a
        // phone in landscape.
        actions: [
          SizedBox(
            width: math.min(280, MediaQuery.sizeOf(context).width * 0.44),
            child: SearchFieldArrows(
              child: TextField(
                key: const Key('country-search'),
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: (value) => setState(() => _query = value.trim()),
                textAlignVertical: TextAlignVertical.center,
                style: const TextStyle(color: Colors.white, fontSize: 16),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search, color: Colors.white38),
                  hintText: 'Search',
                  hintStyle: const TextStyle(color: Colors.white38),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  filled: true,
                  fillColor: context.colors.card,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: SafeArea(
        child: found.isEmpty
            ? Center(
                child: Text(
                  'Nothing matches "$_query"',
                  style: const TextStyle(color: Colors.white70),
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                itemCount: found.length,
                itemBuilder: (context, index) => _CountryRow(found[index]),
              ),
      ),
    );
  }
}

class _CountryRow extends StatelessWidget {
  const _CountryRow(this.country);

  final FlagEntry country;

  @override
  Widget build(BuildContext context) => FocusableTile(
    key: Key('country-${country.code}'),
    borderRadius: 14,
    semanticLabel: country.name,
    onTap: () => Navigator.of(context).pop(country.code),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          CountryFlag(country.code, size: 32),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              country.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 16),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            NumberFormat.decimalPattern().format(country.count),
            style: const TextStyle(color: Colors.white54),
          ),
        ],
      ),
    ),
  );
}
