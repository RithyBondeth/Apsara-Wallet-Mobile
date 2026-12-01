import 'package:apsara_wallet_mobile/core/networks/dio_client.dart';
import 'package:apsara_wallet_mobile/core/storage/token_storage.dart';
import 'package:apsara_wallet_mobile/features/auth/application/auth_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One refresh for a burst of 401s, with account-bound retries and persistence.
class AuthInterceptor extends Interceptor {
  AuthInterceptor(this.ref, {Dio Function()? refreshClient})
    : _refreshClient = refreshClient;

  final Ref ref;
  final Dio Function()? _refreshClient;
  Future<String?>? _refreshing;
  static const _retriedFlag = 'auth_retried';
  static const _epochKey = 'auth_session_epoch';
  static const _tokenPaths = {
    '/auth/login',
    '/auth/register',
    '/auth/refresh',
    '/auth/logout',
    '/auth/forgot-password',
    '/auth/reset-password',
    '/auth/social/providers',
    '/auth/social/start',
    '/auth/social/complete',
  };
  bool _isAuthPath(String path) => _tokenPaths.any(path.endsWith);
  TokenStorage get _storage => ref.read(tokenStorageProvider);

  Dio _bare() =>
      _refreshClient?.call() ??
      Dio(
        BaseOptions(
          baseUrl: resolveApiBaseUrl(),
          connectTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 30),
        ),
      );

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!_isAuthPath(options.path)) {
      final epoch = _storage.sessionEpoch;
      final token = await _storage.readAccessToken();
      options.extra[_epochKey] = epoch;
      if (epoch == _storage.sessionEpoch &&
          token != null &&
          !options.headers.containsKey('Authorization')) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    if (err.response?.statusCode != 401 ||
        _isAuthPath(options.path) ||
        options.extra[_retriedFlag] == true) {
      return handler.next(err);
    }
    final epoch = options.extra[_epochKey] as int?;
    if (epoch == null || epoch != _storage.sessionEpoch) {
      return handler.next(err);
    }

    // A late 401 may have been sent before another request completed refresh.
    final access = await _storage.readAccessToken();
    String? newAccess;
    if (access != null &&
        options.headers['Authorization'] != 'Bearer $access') {
      newAccess = access;
    } else {
      _refreshing ??= _refresh(epoch).whenComplete(() => _refreshing = null);
      newAccess = await _refreshing;
    }
    if (newAccess == null || epoch != _storage.sessionEpoch) {
      return handler.next(err);
    }
    options.headers['Authorization'] = 'Bearer $newAccess';
    options.extra[_retriedFlag] = true;
    final bare = _bare();
    try {
      handler.resolve(await bare.fetch<dynamic>(options));
    } on DioException catch (e) {
      handler.next(e);
    } finally {
      bare.close(force: true);
    }
  }

  Future<String?> _refresh(int epoch) async {
    final refreshToken = await _storage.readRefreshToken();
    if (epoch != _storage.sessionEpoch) return null;
    if (refreshToken == null) {
      await _signOut(epoch);
      return null;
    }
    final bare = _bare();
    try {
      final res = await bare.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refreshToken': refreshToken},
      );
      final access = res.data?['accessToken'] as String?;
      final refresh = res.data?['refreshToken'] as String?;
      if (access == null || refresh == null) {
        await _signOut(epoch);
        return null;
      }
      final saved = await _storage.replaceTokens(
        expectedRefreshToken: refreshToken,
        expectedEpoch: epoch,
        accessToken: access,
        refreshToken: refresh,
      );
      return saved ? access : null;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status != null && status >= 400 && status < 500) {
        await _signOut(epoch);
      }
      return null; // Offline/5xx preserves the session for a later attempt.
    } finally {
      bare.close(force: true);
    }
  }

  Future<void> _signOut(int epoch) async {
    if (epoch != _storage.sessionEpoch) return;
    ref.read(authControllerProvider.notifier).onSessionExpired();
    await _storage.clear();
  }
}
