import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../storages/json_cache.dart';

/// Persists the auth session (JWT pair + a small cached user blob) in the
/// platform secure store — Keychain on iOS, EncryptedSharedPreferences on
/// Android — so tokens survive app restarts without touching plain prefs.
class TokenStorage {
  TokenStorage(this._storage);

  final FlutterSecureStorage _storage;
  Future<void> _pending = Future.value();
  int _sessionEpoch = 0;
  int get sessionEpoch => _sessionEpoch;

  Future<T> _serialized<T>(Future<T> Function() operation) {
    final next = _pending.then((_) => operation());
    _pending = next.then<void>(
      (_) {},
      onError: (Object _, StackTrace stackTrace) {},
    );
    return next;
  }

  static const _kAccess = 'auth_access_token';
  static const _kRefresh = 'auth_refresh_token';
  static const _kUser = 'auth_user';

  Future<void> clearLocalLock() async {
    for (final k in [
      'lock_pin_hash',
      'lock_pin_salt',
      'lock_biometric_enabled',
      'lock_bg_timeout_seconds',
    ]) {
      await _storage.delete(key: 'device_$k');
    }
  }

  Future<bool> readLocalActive() => _pending.then(
    (_) async => await _storage.read(key: 'device_session_active') == 'true',
  );
  Future<void> setLocalActive(bool active) => _serialized(
    () => active
        ? _storage.write(key: 'device_session_active', value: 'true')
        : _storage.delete(key: 'device_session_active'),
  );

  Future<String?> readAccessToken() =>
      _pending.then((_) => _storage.read(key: _kAccess));
  Future<String?> readRefreshToken() =>
      _pending.then((_) => _storage.read(key: _kRefresh));
  Future<String?> readUser() =>
      _pending.then((_) => _storage.read(key: _kUser));

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) {
    _sessionEpoch++;
    return _serialized(() => _writeTokens(accessToken, refreshToken));
  }

  Future<void> _writeTokens(String accessToken, String refreshToken) async {
    await _storage.write(key: _kAccess, value: accessToken);
    await _storage.write(key: _kRefresh, value: refreshToken);
  }

  /// A delayed refresh cannot recreate a logged-out session or overwrite a
  /// newly signed-in account. The comparison and writes share the clear queue.
  Future<bool> replaceTokens({
    required String expectedRefreshToken,
    required int expectedEpoch,
    required String accessToken,
    required String refreshToken,
  }) => _serialized(() async {
    if (_sessionEpoch != expectedEpoch ||
        await _storage.read(key: _kRefresh) != expectedRefreshToken) {
      return false;
    }
    await _writeTokens(accessToken, refreshToken);
    return true;
  });

  Future<void> saveUser(String userJson, {int? expectedEpoch}) =>
      _serialized(() async {
        if (expectedEpoch != null && expectedEpoch != _sessionEpoch) return;
        await _storage.write(key: _kUser, value: userJson);
      });

  /// Wipes the whole session — used on logout and when a refresh fails.
  Future<void> clear() {
    _sessionEpoch++;
    return _serialized(() async {
      await _storage.delete(key: 'device_session_active');
      await _storage.delete(key: _kAccess);
      await _storage.delete(key: _kRefresh);
      await _storage.delete(key: _kUser);
      for (final key in [
        'lock_pin_hash',
        'lock_pin_salt',
        'lock_biometric_enabled',
        'lock_bg_timeout_seconds',
      ]) {
        await _storage.delete(key: key);
      }
      await JsonCache.clearFinancialData();
    });
  }
}

final tokenStorageProvider = Provider<TokenStorage>((ref) {
  // Android encryption is on by default in this version (the old
  // `encryptedSharedPreferences` flag is deprecated); iOS uses the Keychain.
  return TokenStorage(const FlutterSecureStorage());
});
