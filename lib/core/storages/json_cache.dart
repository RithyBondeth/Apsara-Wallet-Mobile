import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/account_session_provider.dart';

/// A tiny last-good cache for raw API JSON list responses, keyed by a
/// [StorageKeys] string and stored in SharedPrefs. Lets data screens serve the
/// most recent successful fetch while the network is unreachable.
class JsonCache {
  JsonCache({this.userId, bool Function()? isActive}) : _isActive = isActive;

  final String? userId;
  final bool Function()? _isActive;
  String _key(String key) => 'account_cache:${userId ?? "signed-out"}:$key';

  Future<void> writeList(String key, List<dynamic> data) async {
    if (userId?.startsWith('local:') == true) return;
    final prefs = await SharedPreferences.getInstance();
    if (_isActive?.call() == false) return;
    await prefs.setString(_key(key), jsonEncode(data));
  }

  Future<List<dynamic>?> readList(String key) async {
    if (userId?.startsWith('local:') == true) return null;
    final prefs = await SharedPreferences.getInstance();
    if (_isActive?.call() == false) return null;
    final raw = prefs.getString(_key(key));
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is List ? decoded : null;
    } catch (_) {
      return null; // corrupt cache → treat as absent
    }
  }

  /// Also removes legacy unscoped snapshots; they must never be migrated into
  /// an account because their owner cannot be determined.
  static Future<void> clearFinancialData() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs
        .getKeys()
        .where(
          (key) =>
              key.startsWith('account_cache:') || key.startsWith('cached_'),
        )
        .toList();
    for (final key in keys) {
      await prefs.remove(key);
    }
  }
}

final jsonCacheProvider = Provider<JsonCache>((ref) {
  final userId = ref.watch(accountSessionProvider);
  var active = true;
  ref.onDispose(() => active = false);
  return JsonCache(userId: userId, isActive: () => active);
});
