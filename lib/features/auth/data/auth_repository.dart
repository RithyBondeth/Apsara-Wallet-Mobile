import '../../../core/local/local_store.dart';
import '../../../core/local/local_ledger.dart';
import 'dart:convert';
import 'dart:math';

import 'package:apsara_wallet_mobile/core/networks/api_client.dart';
import 'package:apsara_wallet_mobile/core/storage/token_storage.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import 'auth_models.dart';

/// Raised when an auth call fails; [message] is already human-readable
/// (surfaced straight from the backend where possible).
class AuthException implements Exception {
  AuthException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Talks to the backend `auth` endpoints and owns session persistence.
/// The UI never touches tokens directly — it goes through here.
class AuthRepository {
  AuthRepository(this._api, this._storage, {LocalStore? localStore})
    : _local = localStore;

  final LocalStore? _local;

  Future<AuthUser> useOnThisDevice({required String name}) async {
    final user = await _local!.transaction((s) {
      final p = s['profile'] as Map<String, dynamic>;
      if ((s['wallets'] as List).isEmpty && p['fullName'] == 'My Wallet') {
        p['fullName'] = name;
      }
      return AuthUser.fromJson(p);
    });
    await _storage.clear();
    await _storage.setLocalActive(true);
    return user;
  }

  final ApiClient _api;
  final TokenStorage _storage;

  Future<List<SocialProvider>> enabledSocialProviders() async {
    final res = await _api.get<Map<String, dynamic>>('/auth/social/providers');
    final providers = res.data?['providers'];
    return providers is List
        ? providers
              .map(SocialProvider.fromJson)
              .whereType<SocialProvider>()
              .toList()
        : const [];
  }

  Future<AuthUser?> loginWithProvider(SocialProvider provider) async {
    final epoch = _storage.sessionEpoch;
    final proof = await _authorizeWithProvider(provider);
    if (proof == null) return null;
    if (epoch != _storage.sessionEpoch) throw AuthException('Session changed');
    final res = await _api.post<Map<String, dynamic>>(
      '/auth/social/complete',
      data: proof,
    );
    if (!res.success || res.data == null) throw AuthException(res.message);
    if (epoch != _storage.sessionEpoch) throw AuthException('Session changed');
    return _persistSession(AuthTokens.fromJson(res.data!));
  }

  Future<Map<String, String>?> _authorizeWithProvider(
    SocialProvider provider,
  ) async {
    final random = Random.secure();
    final verifier = _base64Url(List.generate(32, (_) => random.nextInt(256)));
    final challenge = _base64Url(sha256.convert(ascii.encode(verifier)).bytes);
    final res = await _api.post<Map<String, dynamic>>(
      '/auth/social/start',
      data: {'provider': provider.name, 'codeChallenge': challenge},
    );
    if (!res.success || res.data == null) throw AuthException(res.message);

    final url = Uri.tryParse(res.data?['authorizationUrl'] as String? ?? '');
    final state = res.data?['state'];
    final providerHost = switch (provider) {
      SocialProvider.google => 'accounts.google.com',
      SocialProvider.telegram => 'oauth.telegram.org',
    };
    if (url == null ||
        url.scheme != 'https' ||
        url.host != providerHost ||
        state is! String ||
        state.isEmpty ||
        url.queryParameters['state'] != state) {
      throw AuthException('Invalid or expired social sign-in');
    }

    const callbackScheme = 'apsarawallet-auth';
    final String response;
    try {
      response = await FlutterWebAuth2.authenticate(
        url: url.toString(),
        callbackUrlScheme: callbackScheme,
        options: const FlutterWebAuth2Options(timeout: 600),
      );
    } on PlatformException catch (error) {
      if (error.code == 'CANCELED') return null;
      throw AuthException('Social sign-in is temporarily unavailable');
    }

    final callback = Uri.tryParse(response);
    if (callback == null ||
        callback.scheme != callbackScheme ||
        callback.host != 'callback' ||
        callback.queryParameters['state'] != state) {
      throw AuthException('Invalid or expired social sign-in');
    }
    if (callback.queryParameters['error'] == 'cancelled') return null;
    final code = callback.queryParameters['code'];
    if (code == null ||
        code.isEmpty ||
        callback.queryParameters.containsKey('error')) {
      throw AuthException('Invalid or expired social sign-in');
    }
    return {'code': code, 'state': state, 'codeVerifier': verifier};
  }

  String _base64Url(List<int> bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');

  Future<AuthUser> register({
    required String email,
    required String fullName,
    required String password,
    String? phone,
  }) async {
    final res = await _api.post<Map<String, dynamic>>(
      '/auth/register',
      data: {
        'email': email,
        'fullName': fullName,
        'password': password,
        if (phone != null && phone.isNotEmpty) 'phone': phone,
      },
    );
    if (!res.success || res.data == null) {
      throw AuthException(res.message);
    }
    final tokens = AuthTokens.fromJson(res.data!);
    return _persistSession(tokens, fullName: fullName);
  }

  Future<AuthUser> login({
    required String email,
    required String password,
  }) async {
    final res = await _api.post<Map<String, dynamic>>(
      '/auth/login',
      data: {'email': email, 'password': password},
    );
    if (!res.success || res.data == null) {
      throw AuthException(res.message);
    }
    final tokens = AuthTokens.fromJson(res.data!);
    return _persistSession(tokens);
  }

  /// Fetches the authoritative profile from `/auth/me` (bearer attached by the
  /// interceptor) and caches it. Returns null on failure — callers keep the
  /// token-derived user in that case. This is what makes the real name show
  /// after a plain login (the token alone carries only id + email).
  Future<AuthUser?> fetchProfile() async {
    if (await _storage.readLocalActive()) {
      return AuthUser.fromJson(
        (await _local!.snapshot())['profile'] as Map<String, dynamic>,
      );
    }
    final epoch = _storage.sessionEpoch;
    final res = await _api.get<Map<String, dynamic>>('/auth/me');
    if (epoch != _storage.sessionEpoch) return null;
    if (!res.success || res.data == null) return null;
    final data = res.data!;
    if (data['id'] is! String) return null;
    final user = AuthUser.fromJson(data);
    await _storage.saveUser(jsonEncode(user.toJson()), expectedEpoch: epoch);
    return user;
  }

  /// Updates the user's name/phone via `PATCH /auth/me` and caches the result.
  Future<AuthUser> updateProfile({String? fullName, String? phone}) async {
    if (await _storage.readLocalActive()) {
      return _local!.transaction((s) {
        final p = s['profile'] as Map<String, dynamic>;
        if (fullName != null) p['fullName'] = LocalLedger.text(fullName, 120);
        if (phone != null) p['phone'] = phone;
        return AuthUser.fromJson(p);
      });
    }
    final epoch = _storage.sessionEpoch;
    final res = await _api.patch<Map<String, dynamic>>(
      '/auth/me',
      data: {'fullName': ?fullName, 'phone': ?phone},
    );
    if (!res.success || res.data == null) {
      throw AuthException(res.message);
    }
    if (epoch != _storage.sessionEpoch) throw AuthException('Session changed');
    final user = AuthUser.fromJson(res.data!);
    await _storage.saveUser(jsonEncode(user.toJson()), expectedEpoch: epoch);
    return user;
  }

  /// Requests a password reset. Returns the reset token when the backend
  /// provides one (dev builds return it directly since there's no email
  /// service); null otherwise (unknown account, or production).
  Future<String?> requestPasswordReset(String email) async {
    final res = await _api.post<Map<String, dynamic>>(
      '/auth/forgot-password',
      data: {'email': email},
    );
    if (!res.success) throw AuthException(res.message);
    return res.data?['resetToken'] as String?;
  }

  /// Sets a new password using a reset token. Returns false on an invalid or
  /// expired token.
  Future<bool> resetPassword({
    required String token,
    required String newPassword,
  }) async {
    final res = await _api.post<Map<String, dynamic>>(
      '/auth/reset-password',
      data: {'token': token, 'newPassword': newPassword},
    );
    return res.success;
  }

  /// Signed-in password change. The server verifies [currentPassword] and
  /// revokes every other session; this device's tokens stay valid. Throws
  /// [AuthException] with the server's reason (wrong current password, too
  /// weak, same as before).
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (await _storage.readLocalActive()) {
      throw AuthException('Unavailable in device mode');
    }
    final res = await _api.post<Map<String, dynamic>>(
      '/auth/me/change-password',
      data: {'currentPassword': currentPassword, 'newPassword': newPassword},
    );
    if (!res.success) throw AuthException(res.message);
  }

  /// Permanently deletes the account (verifying [password] server-side), then
  /// wipes local session state. Throws [AuthException] on failure (e.g. wrong
  /// password) and leaves the session intact so the user can retry.
  Future<void> deleteAccount(String password) async {
    if (await _storage.readLocalActive()) {
      await _local!.reset();
      await _storage.clearLocalLock();
      await _storage.clear();
      return;
    }
    final res = await _api.delete<Map<String, dynamic>>(
      '/auth/me',
      data: {'password': password},
    );
    if (!res.success) throw AuthException(res.message);
    await _storage.clear();
  }

  Future<bool> deleteSocialAccount(SocialProvider provider) async {
    final epoch = _storage.sessionEpoch;
    final proof = await _authorizeWithProvider(provider);
    if (proof == null) return false;
    if (epoch != _storage.sessionEpoch) throw AuthException('Session changed');
    final res = await _api.delete<Map<String, dynamic>>(
      '/auth/me/social',
      data: proof,
    );
    if (!res.success) throw AuthException(res.message);
    if (epoch != _storage.sessionEpoch) throw AuthException('Session changed');
    await _storage.clear();
    return true;
  }

  /// Best-effort server-side revocation, then always clears local state so the
  /// user is signed out even if the network call fails.
  Future<void> logout() async {
    final refresh = await _storage.readRefreshToken();
    await _storage.clear();
    if (refresh != null) {
      await _api.post<Map<String, dynamic>>(
        '/auth/logout',
        data: {'refreshToken': refresh},
      );
    }
  }

  /// Rebuilds the session on app start. Returns the user when a usable token
  /// pair exists (refreshing a stale access token if needed), else null.
  Future<AuthUser?> restoreSession() async {
    if (await _storage.readLocalActive()) {
      return AuthUser.fromJson(
        (await _local!.snapshot())['profile'] as Map<String, dynamic>,
      );
    }
    final access = await _storage.readAccessToken();
    final refresh = await _storage.readRefreshToken();
    if (access == null || refresh == null) return null;

    if (!isJwtExpired(access)) {
      return _cachedOrDecodedUser(access);
    }

    // Access token is stale — try to rotate it with the refresh token.
    final rotated = await _tryRefresh(refresh);
    switch (rotated) {
      case _Rotated(:final tokens):
        return _cachedOrDecodedUser(tokens.accessToken);
      case _Rejected():
        // The server refused the refresh token: the session is really over.
        await _storage.clear();
        return null;
      case _Unreachable():
        // No answer at all (offline, server down). The refresh token may well
        // still be valid, so keep it and open on the cached user; the next
        // request that gets a 401 will retry the refresh with a connection.
        // Clearing here used to sign people out — permanently, since they
        // could not log back in offline — for opening the app on a plane.
        return _cachedOrDecodedUser(access);
    }
  }

  Future<_RefreshOutcome> _tryRefresh(String refreshToken) async {
    final epoch = _storage.sessionEpoch;
    final res = await _api.post<Map<String, dynamic>>(
      '/auth/refresh',
      data: {'refreshToken': refreshToken},
    );
    if (res.success && res.data != null) {
      final tokens = AuthTokens.fromJson(res.data!);
      final saved = await _storage.replaceTokens(
        expectedRefreshToken: refreshToken,
        expectedEpoch: epoch,
        accessToken: tokens.accessToken,
        refreshToken: tokens.refreshToken,
      );
      return saved ? _Rotated(tokens) : const _Rejected();
    }
    // Only a 4xx is the server's verdict on the token. No status (offline,
    // timeout) or a 5xx says nothing about the token, so treat both as
    // unreachable and try again later.
    final status = res.statusCode;
    final rejected = status != null && status >= 400 && status < 500;
    return rejected ? const _Rejected() : const _Unreachable();
  }

  Future<AuthUser> _persistSession(
    AuthTokens tokens, {
    String? fullName,
  }) async {
    final decoded = AuthUser.fromAccessToken(tokens.accessToken);
    if (decoded == null || decoded.id.isEmpty) {
      throw AuthException('Invalid session');
    }
    final previous = await _readCachedUser();
    if (previous != null && previous.id != decoded.id) await _storage.clear();
    await _storage.setLocalActive(false);
    await _storage.saveTokens(
      accessToken: tokens.accessToken,
      refreshToken: tokens.refreshToken,
    );
    var user = decoded;
    if (fullName != null) {
      user = user.copyWith(fullName: fullName);
    } else {
      // Keep a previously known display name if it belongs to this account.
      final cached = await _readCachedUser();
      if (cached != null && cached.id == user.id) {
        user = user.copyWith(fullName: cached.fullName);
      }
    }
    await _storage.saveUser(jsonEncode(user.toJson()));
    return user;
  }

  /// Prefer the cached user (it may carry a display name), falling back to what
  /// the token alone can tell us.
  Future<AuthUser> _cachedOrDecodedUser(String accessToken) async {
    final decoded = AuthUser.fromAccessToken(accessToken);
    final cached = await _readCachedUser();
    if (decoded != null && cached?.id == decoded.id) return cached!;
    return decoded ?? cached ?? const AuthUser(id: '', email: '');
  }

  Future<AuthUser?> _readCachedUser() async {
    final raw = await _storage.readUser();
    if (raw == null) return null;
    try {
      return AuthUser.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    ref.watch(cloudApiClientProvider),
    ref.watch(tokenStorageProvider),
    localStore: ref.watch(localStoreProvider),
  );
});

final enabledSocialProvidersProvider =
    FutureProvider.autoDispose<List<SocialProvider>>((ref) {
      if (kIsWeb ||
          !const {
            TargetPlatform.android,
            TargetPlatform.iOS,
            TargetPlatform.macOS,
          }.contains(defaultTargetPlatform)) {
        return const [];
      }
      return ref.watch(authRepositoryProvider).enabledSocialProviders();
    });

/// What came back from trying to rotate the refresh token at boot.
sealed class _RefreshOutcome {
  const _RefreshOutcome();
}

final class _Rotated extends _RefreshOutcome {
  const _Rotated(this.tokens);
  final AuthTokens tokens;
}

/// The server answered and refused the token.
final class _Rejected extends _RefreshOutcome {
  const _Rejected();
}

/// No answer at all — offline or the server is down.
final class _Unreachable extends _RefreshOutcome {
  const _Unreachable();
}
