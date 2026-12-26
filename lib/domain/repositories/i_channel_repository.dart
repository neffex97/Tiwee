import 'package:tiwee/domain/entities/category_entity.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/domain/entities/country_entity.dart';

/// Catalog data that is kept on the device and can be renewed.
abstract class ICatalogSource {
  /// Whether the data being served is out of date or incomplete.
  bool get needsRefresh;

  /// Downloads new data and replaces the old. When that fails this throws,
  /// and the old data stays both in memory and on disk.
  ///
  /// With [reuseRecent], files that arrived during a first load that was only
  /// partly successful are used again instead of being downloaded twice.
  Future<void> refresh({bool reuseRecent = false});
}

/// Repository interface for channel-related operations
/// Following Dependency Inversion Principle - domain defines the contract
abstract class IChannelRepository implements ICatalogSource {
  /// Fetches every playable channel.
  ///
  /// Channels without a working stream entry, and channels that have shut
  /// down, are never returned: the app cannot play them.
  Future<List<ChannelEntity>> getChannels({bool includeNsfw = false});

  /// Fetches channels by category
  Future<List<ChannelEntity>> getChannelsByCategory(String categoryId);

  /// Fetches channels by country code
  Future<List<ChannelEntity>> getChannelsByCountry(String countryCode);

  /// Fetches a single channel by ID
  Future<ChannelEntity?> getChannelById(String channelId);
}

/// Repository interface for category-related operations
abstract class ICategoryRepository implements ICatalogSource {
  /// Fetches all available categories
  Future<List<CategoryEntity>> getCategories();

  /// Fetches a category by ID
  Future<CategoryEntity?> getCategoryById(String categoryId);
}

/// Repository interface for country-related operations
abstract class ICountryRepository implements ICatalogSource {
  /// Fetches all available countries
  Future<List<CountryEntity>> getCountries();

  /// Fetches a country by code
  Future<CountryEntity?> getCountryByCode(String countryCode);
}
