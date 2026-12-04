import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:apsara_wallet_mobile/core/networks/interceptors/auth_interceptor.dart';
import 'package:apsara_wallet_mobile/core/storage/token_storage.dart';

class _Adapter implements HttpClientAdapter {
  final started = Completer<void>();
  final twoFailures = Completer<void>();
  final releaseRefresh = Completer<void>();
  final lateRequest = Completer<void>();
  int refreshes = 0;
  int failures = 0;

  ResponseBody json(Object data, int status) => ResponseBody.fromString(
    jsonEncode(data),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path == '/auth/refresh') {
      refreshes++;
      if (!started.isCompleted) started.complete();
      await releaseRefresh.future;
      return json({
        'accessToken': 'new-access',
        'refreshToken': 'new-refresh',
      }, 200);
    }
    if (options.headers['Authorization'] == 'Bearer old-access') {
      if (options.path == '/late') await lateRequest.future;
      failures++;
      if (failures == 2) twoFailures.complete();
      return json({'message': 'Expired'}, 401);
    }
    return json({'ok': true}, 200);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late TokenStorage storage;
  late _Adapter adapter;
  late ProviderContainer container;
  late Dio dio;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    storage = TokenStorage(const FlutterSecureStorage());
    await storage.saveTokens(
      accessToken: 'old-access',
      refreshToken: 'old-refresh',
    );
    adapter = _Adapter();
    final client = Provider<Dio>((ref) {
      final value = Dio()..httpClientAdapter = adapter;
      value.interceptors.add(
        AuthInterceptor(
          ref,
          refreshClient: () => Dio()..httpClientAdapter = adapter,
        ),
      );
      return value;
    });
    container = ProviderContainer(
      overrides: [tokenStorageProvider.overrideWithValue(storage)],
    );
    dio = container.read(client);
  });
  tearDown(() {
    dio.close(force: true);
    container.dispose();
  });

  test(
    'a burst of 401s rotates once and retries both original requests',
    () async {
      final responses = Future.wait([
        dio.get<dynamic>('/wallets'),
        dio.get<dynamic>('/transactions'),
      ]);
      await adapter.started.future;
      await adapter.twoFailures.future;
      adapter.releaseRefresh.complete();
      expect((await responses).map((r) => r.statusCode), [200, 200]);
      expect(adapter.refreshes, 1);
      expect(await storage.readRefreshToken(), 'new-refresh');
    },
  );

  test('a delayed old-token 401 reuses the completed refresh', () async {
    final late = dio.get<dynamic>('/late');
    final first = dio.get<dynamic>('/wallets');
    await adapter.started.future;
    adapter.releaseRefresh.complete();
    expect((await first).statusCode, 200);
    adapter.lateRequest.complete();
    expect((await late).statusCode, 200);
    expect(adapter.refreshes, 1);
  });

  test(
    'a late refresh cannot restore logout or overwrite the next account',
    () async {
      final pending = dio.get<dynamic>('/wallets');
      final rejected = expectLater(pending, throwsA(isA<DioException>()));
      await adapter.started.future;
      await storage.clear();
      await storage.saveTokens(
        accessToken: 'account-b-access',
        refreshToken: 'account-b-refresh',
      );
      adapter.releaseRefresh.complete();
      await rejected;
      expect(await storage.readAccessToken(), 'account-b-access');
      expect(await storage.readRefreshToken(), 'account-b-refresh');
    },
  );
}
