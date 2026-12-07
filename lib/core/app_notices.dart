import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A short, user-facing message shown behind the top bar's bell.
///
/// Notices are shown on screen and may be photographed or shared, so their
/// text must never carry a playlist URL, credentials or raw error text.
class AppNotice extends Equatable {
  const AppNotice({
    required this.id,
    required this.title,
    required this.message,
  });

  /// Identifies the notice: posting the same id again replaces it.
  final String id;
  final String title;
  final String message;

  @override
  List<Object?> get props => [id, title, message];
}

/// The notices waiting behind the bell, oldest first.
class AppNoticesNotifier extends Notifier<List<AppNotice>> {
  @override
  List<AppNotice> build() => const [];

  /// Adds [n], or replaces the notice that has the same id in place.
  void post(AppNotice n) {
    final index = state.indexWhere((existing) => existing.id == n.id);
    if (index == -1) {
      state = [...state, n];
    } else {
      state = [...state]..[index] = n;
    }
  }

  void dismiss(String id) {
    if (!state.any((n) => n.id == id)) return;
    state = [
      for (final n in state)
        if (n.id != id) n,
    ];
  }

  void clear() {
    if (state.isEmpty) return;
    state = const [];
  }
}

final appNoticesProvider =
    NotifierProvider<AppNoticesNotifier, List<AppNotice>>(
      AppNoticesNotifier.new,
    );
