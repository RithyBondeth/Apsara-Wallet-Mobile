import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:apsara_wallet_mobile/core/networks/api_client.dart';
import 'package:apsara_wallet_mobile/core/providers/account_session_provider.dart';
import 'package:apsara_wallet_mobile/core/storage/token_storage.dart';
import 'package:apsara_wallet_mobile/core/storages/json_cache.dart';
import 'package:apsara_wallet_mobile/core/storages/storage_keys.dart';
import 'package:apsara_wallet_mobile/features/wallets/data/wallet_api.dart';
import 'package:apsara_wallet_mobile/features/wallets/data/wallet_providers.dart';

class _WalletApi extends WalletApi {
  _WalletApi() : super(ApiClient(Dio()));
  Future<List<dynamic>> Function() response = () async => [];
  @override
  Future<List<dynamic>> fetchRaw() => response();
}

List<dynamic> rows(String user) => [
  {
    'id': '$user-wallet',
    'name': '$user private wallet',
    'kind': 'cash',
    'balanceKhr': 1000,
  },
];

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test(
    'persistent snapshots are isolated by account and legacy data is ignored',
    () async {
      final a = JsonCache(userId: 'A');
      final b = JsonCache(userId: 'B');
      await a.writeList(StorageKeys.cachedWallets, rows('A'));
      expect(await b.readList(StorageKeys.cachedWallets), isNull);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        StorageKeys.cachedWallets,
        '[{"name":"legacy private data"}]',
      );
      expect(await b.readList(StorageKeys.cachedWallets), isNull);
      await TokenStorage(const FlutterSecureStorage()).clear();
      expect(await a.readList(StorageKeys.cachedWallets), isNull);
      expect(prefs.containsKey(StorageKeys.cachedWallets), isFalse);
    },
  );

  test(
    'switching accounts removes loaded values before the next fetch finishes',
    () async {
      final api = _WalletApi()..response = () async => rows('A');
      final c = ProviderContainer(
        overrides: [walletApiProvider.overrideWithValue(api)],
      );
      addTearDown(c.dispose);
      c.read(accountSessionProvider.notifier).state = 'A';
      final subscription = c.listen(walletsProvider, (_, _) {});
      addTearDown(subscription.close);
      expect(
        (await c.read(walletsProvider.future)).single.name,
        'A private wallet',
      );
      final bResponse = Completer<List<dynamic>>();
      api.response = () => bResponse.future;
      c.read(accountSessionProvider.notifier).state = 'B';
      await c.pump();
      expect(c.read(walletsProvider).valueOrNull ?? [], isEmpty);
      bResponse.complete(rows('B'));
      expect(
        (await c.read(walletsProvider.future)).single.name,
        'B private wallet',
      );
    },
  );

  test(
    'an offline second account cannot fall back to the first snapshot',
    () async {
      final api = _WalletApi()..response = () async => rows('A');
      final c = ProviderContainer(
        overrides: [walletApiProvider.overrideWithValue(api)],
      );
      addTearDown(c.dispose);
      c.read(accountSessionProvider.notifier).state = 'A';
      await c.read(walletsProvider.future);
      api.response = () async => throw Exception('offline');
      c.read(accountSessionProvider.notifier).state = 'B';
      await expectLater(c.read(walletsProvider.future), throwsException);
      expect(c.read(walletsProvider).valueOrNull ?? [], isEmpty);
    },
  );

  test(
    'a previous account response cannot write the next account cache',
    () async {
      final oldResponse = Completer<List<dynamic>>();
      final api = _WalletApi()..response = () => oldResponse.future;
      final c = ProviderContainer(
        overrides: [walletApiProvider.overrideWithValue(api)],
      );
      addTearDown(c.dispose);
      c.read(accountSessionProvider.notifier).state = 'A';
      final old = c.read(walletsProvider.future);
      api.response = () async => rows('B');
      c.read(accountSessionProvider.notifier).state = 'B';
      expect(
        (await c.read(walletsProvider.future)).single.name,
        'B private wallet',
      );
      oldResponse.complete(rows('A'));
      await old;
      await Future<void>.delayed(Duration.zero);
      expect(
        (await JsonCache(
          userId: 'B',
        ).readList(StorageKeys.cachedWallets))!.single['id'],
        'B-wallet',
      );
      expect(
        await JsonCache(userId: 'A').readList(StorageKeys.cachedWallets),
        isNull,
      );
    },
  );
}
