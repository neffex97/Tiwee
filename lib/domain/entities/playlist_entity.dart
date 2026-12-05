import 'package:equatable/equatable.dart';

/// Supported playlist source formats.
enum PlaylistType { m3u, xtream }

/// Classification of an entry inside a playlist.
enum MediaKind { live, movie, series }

/// User-added playlist source stored alongside the built-in catalog.
class Playlist extends Equatable {
  const Playlist({
    required this.id,
    required this.name,
    required this.url,
    required this.addedAt,
    this.type = PlaylistType.m3u,
    this.isAdult = false,
    this.updatedAt,
    this.channelCount = 0,
    this.userAgent,
    this.hasCredentials = false,
  });

  factory Playlist.fromJson(Map<String, dynamic> json) {
    final rawType = json['type'] as String?;
    final rawUpdated = json['updatedAt'] as String?;
    return Playlist(
      id: json['id'] as String,
      name: json['name'] as String,
      url: json['url'] as String,
      addedAt: DateTime.parse(json['addedAt'] as String),
      type: PlaylistType.values.firstWhere(
        (value) => value.name == rawType,
        orElse: () => PlaylistType.m3u,
      ),
      isAdult: json['isAdult'] as bool? ?? false,
      updatedAt: rawUpdated == null ? null : DateTime.parse(rawUpdated),
      channelCount: json['channelCount'] as int? ?? 0,
      userAgent: json['userAgent'] as String?,
      hasCredentials: json['hasCredentials'] as bool? ?? false,
    );
  }

  final String id;
  final String name;
  final String url;
  final PlaylistType type;
  final bool isAdult;
  final DateTime addedAt;
  final DateTime? updatedAt;
  final int channelCount;
  final String? userAgent;
  final bool hasCredentials;

  /// Hostname extracted from [url] so credentials/paths are never surfaced.
  String get host => Uri.tryParse(url)?.host ?? '';

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'url': url,
      'type': type.name,
      'isAdult': isAdult,
      'addedAt': addedAt.toIso8601String(),
      'updatedAt': updatedAt?.toIso8601String(),
      'channelCount': channelCount,
      'userAgent': userAgent,
      'hasCredentials': hasCredentials,
    };
  }

  Playlist copyWith({
    String? id,
    String? name,
    String? url,
    PlaylistType? type,
    bool? isAdult,
    DateTime? addedAt,
    DateTime? updatedAt,
    int? channelCount,
    String? userAgent,
    bool clearUserAgent = false,
    bool? hasCredentials,
  }) {
    return Playlist(
      id: id ?? this.id,
      name: name ?? this.name,
      url: url ?? this.url,
      type: type ?? this.type,
      isAdult: isAdult ?? this.isAdult,
      addedAt: addedAt ?? this.addedAt,
      updatedAt: updatedAt ?? this.updatedAt,
      channelCount: channelCount ?? this.channelCount,
      userAgent: clearUserAgent ? null : (userAgent ?? this.userAgent),
      hasCredentials: hasCredentials ?? this.hasCredentials,
    );
  }

  /// Never stringify: [url] can embed credentials and Equatable would print
  /// it in debug builds (logs, assertion messages).
  @override
  bool? get stringify => false;

  @override
  List<Object?> get props => [
        id,
        name,
        url,
        type,
        isAdult,
        addedAt,
        updatedAt,
        channelCount,
        userAgent,
        hasCredentials,
      ];
}

/// A single item parsed from a playlist before UI-specific conversion.
class PlaylistEntry extends Equatable {
  const PlaylistEntry({
    required this.name,
    required this.url,
    required this.kind,
    this.group,
    this.logo,
    this.tvgId,
    this.country,
    this.userAgent,
    this.referrer,
  });

  final String name;
  final String url;
  final MediaKind kind;
  final String? group;
  final String? logo;
  final String? tvgId;
  final String? country;
  final String? userAgent;
  final String? referrer;

  /// Never stringify: [url] can embed credentials and Equatable would print
  /// it in debug builds (logs, assertion messages).
  @override
  bool? get stringify => false;

  @override
  List<Object?> get props => [
        name,
        url,
        kind,
        group,
        logo,
        tvgId,
        country,
        userAgent,
        referrer,
      ];
}
