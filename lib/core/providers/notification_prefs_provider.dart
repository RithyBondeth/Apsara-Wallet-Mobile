import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:apsara_wallet_mobile/core/storages/shared_prefs_service.dart';
import 'package:apsara_wallet_mobile/core/storages/storage_keys.dart';

/// The user's notification preferences. All default on except promotions.
class NotificationPrefs {
  const NotificationPrefs({
    this.showUnreadBadge = true,
    this.transactionAlerts = true,
    this.budgetWarnings = true,
    this.promotions = false,
  });

  /// Controls the unread indicator on the dashboard bell.
  final bool showUnreadBadge;
  final bool transactionAlerts;
  final bool budgetWarnings;
  final bool promotions;

  NotificationPrefs copyWith({
    bool? showUnreadBadge,
    bool? transactionAlerts,
    bool? budgetWarnings,
    bool? promotions,
  }) {
    return NotificationPrefs(
      showUnreadBadge: showUnreadBadge ?? this.showUnreadBadge,
      transactionAlerts: transactionAlerts ?? this.transactionAlerts,
      budgetWarnings: budgetWarnings ?? this.budgetWarnings,
      promotions: promotions ?? this.promotions,
    );
  }
}

/// Holds [NotificationPrefs] and persists each toggle to SharedPrefs. Seeded in
/// [main] from storage via a provider override.
class NotificationPrefsNotifier extends StateNotifier<NotificationPrefs> {
  NotificationPrefsNotifier(super.initial, {SharedPrefsService? prefs})
    : _prefs = prefs ?? SharedPrefsService();

  final SharedPrefsService _prefs;

  static Future<NotificationPrefs> loadSaved([
    SharedPrefsService? prefs,
  ]) async {
    final service = prefs ?? SharedPrefsService();
    Future<bool> read(String key, bool fallback) async {
      return service.getBoolOr(key, fallback);
    }

    return NotificationPrefs(
      showUnreadBadge: await read(StorageKeys.notifUnreadBadge, true),
      transactionAlerts: await read(StorageKeys.notifTransactionAlerts, true),
      budgetWarnings: await read(StorageKeys.notifBudgetWarnings, true),
      promotions: await read(StorageKeys.notifPromotions, false),
    );
  }

  Future<void> setShowUnreadBadge(bool value) async {
    state = state.copyWith(showUnreadBadge: value);
    await _prefs.setBool(StorageKeys.notifUnreadBadge, value);
  }

  Future<void> setTransactionAlerts(bool v) async {
    state = state.copyWith(transactionAlerts: v);
    await _prefs.setBool(StorageKeys.notifTransactionAlerts, v);
  }

  Future<void> setBudgetWarnings(bool v) async {
    state = state.copyWith(budgetWarnings: v);
    await _prefs.setBool(StorageKeys.notifBudgetWarnings, v);
  }

  Future<void> setPromotions(bool v) async {
    state = state.copyWith(promotions: v);
    await _prefs.setBool(StorageKeys.notifPromotions, v);
  }
}

final notificationPrefsProvider =
    StateNotifierProvider<NotificationPrefsNotifier, NotificationPrefs>(
      (ref) => NotificationPrefsNotifier(const NotificationPrefs()),
    );
