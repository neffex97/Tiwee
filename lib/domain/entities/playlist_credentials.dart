import 'package:equatable/equatable.dart';

/// Credentials for an authenticated playlist source.
///
/// Stored separately from [Playlist] metadata in platform secure storage and
/// redacted from string/debug output.
class PlaylistCredentials extends Equatable {
  const PlaylistCredentials({
    required this.username,
    required this.password,
  });

  factory PlaylistCredentials.fromJson(Map<String, dynamic> json) {
    return PlaylistCredentials(
      username: json['username'] as String,
      password: json['password'] as String,
    );
  }

  final String username;
  final String password;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'username': username,
      'password': password,
    };
  }

  @override
  bool? get stringify => false;

  @override
  List<Object?> get props => [username, password];

  @override
  String toString() => 'PlaylistCredentials(***)';
}
