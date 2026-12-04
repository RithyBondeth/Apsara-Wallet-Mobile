import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Changed before publishing a new authenticated user. Data providers depend
/// on this boundary, independently of the networking/auth repository graph.
final accountSessionProvider = StateProvider<String?>((ref) => null);

/// Replaces an entire account dataset (e.g. a validated local backup restore)
/// without changing identity or rebuilding authentication.
final accountDataRevisionProvider = StateProvider<int>((ref) => 0);

/// Discard previous AsyncData immediately when identity changes. Riverpod's
/// ordinary reload behavior keeps previous data, which is unsafe across users.
void watchAccountData(Ref ref, void Function() clearPrevious) {
  ref.listen(accountSessionProvider, (previous, next) {
    if (previous != next) clearPrevious();
  });
  ref.watch(accountSessionProvider);
  ref.listen(accountDataRevisionProvider, (previous, next) {
    if (previous != next) clearPrevious();
  });
  ref.watch(accountDataRevisionProvider);
}
