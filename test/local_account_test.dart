import 'dart:convert';
import 'dart:io';
import 'package:cryptography/cryptography.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:apsara_wallet_mobile/core/local/local_api_client.dart';
import 'package:apsara_wallet_mobile/core/local/local_ledger.dart';
import 'package:apsara_wallet_mobile/core/local/local_store.dart';
import 'package:apsara_wallet_mobile/core/networks/api_client.dart';
import 'package:apsara_wallet_mobile/core/networks/models/api_response.dart';
import 'package:apsara_wallet_mobile/core/providers/account_session_provider.dart';
import 'package:apsara_wallet_mobile/core/security/app_lock_storage.dart';
import 'package:apsara_wallet_mobile/core/storage/token_storage.dart';
import 'package:apsara_wallet_mobile/core/storages/json_cache.dart';
import 'package:apsara_wallet_mobile/core/utils/reporting_period.dart';
import 'package:apsara_wallet_mobile/features/auth/application/auth_controller.dart';
import 'package:apsara_wallet_mobile/features/auth/data/auth_repository.dart';
import 'package:apsara_wallet_mobile/features/transactions/data/transaction_api.dart';
import 'package:apsara_wallet_mobile/features/wallets/data/wallet_providers.dart';

class _NoNetwork extends ApiClient {
  _NoNetwork() : super(Dio());
  int calls = 0;
  @override
  Future<ApiResponse<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    calls++;
    throw StateError('Unexpected network request');
  }

  @override
  Future<ApiResponse<T>> post<T>(String path, {dynamic data}) async {
    calls++;
    throw StateError('Unexpected network request');
  }
}

class _CloudAccount extends _NoNetwork {
  static const id = '11111111-1111-4111-8111-111111111111';
  @override
  Future<ApiResponse<T>> post<T>(String path, {dynamic data}) async {
    calls++;
    final payload = base64Url.encode(
      utf8.encode(jsonEncode({'sub': id, 'email': 'cloud@example.com'})),
    );
    final response = path == '/auth/login'
        ? {
            'accessToken': 'eyJhbGciOiJub25lIn0.$payload.signature',
            'refreshToken': 'cloud-refresh',
          }
        : <String, dynamic>{};
    return ApiResponse<T>(
      success: true,
      message: 'ok',
      data: response as T,
      statusCode: 200,
    );
  }

  @override
  Future<ApiResponse<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    calls++;
    final Object response = path == '/auth/me'
        ? {'id': id, 'email': 'cloud@example.com', 'fullName': 'Cloud User'}
        : <dynamic>[];
    return ApiResponse<T>(
      success: true,
      message: 'ok',
      data: response as T,
      statusCode: 200,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late File file;
  late SecretKey key;
  late LocalStore store;
  late LocalApiClient api;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    dir = await Directory.systemTemp.createTemp('apsara-local-test-');
    file = File('${dir.path}/ledger.enc');
    key = await AesGcm.with256bits().newSecretKey();
    store = LocalStore(file: () async => file, key: (_) async => key);
    api = LocalApiClient(store);
    await store.transaction((_) {});
  });
  tearDown(() async {
    await dir.delete(recursive: true);
  });
  Future<Row> post(String path, Row data) async {
    final r = await api.post<Row>(path, data: data);
    expect(r.success, true, reason: r.message);
    return r.data!;
  }

  Future<Row> wallet([int amount = 100000]) => post('/wallets', {
    'name': 'Private cash',
    'kind': 'cash',
    'balanceKhr': amount,
  });
  Future<String> category([String type = 'expense']) async =>
      ((await api.get<List<dynamic>>(
            '/categories',
          )).data!.cast<Row>().firstWhere((r) => r['type'] == type)['id']
          as String);
  Future<Row> tx(
    Row w, {
    int amount = 1000,
    String type = 'expense',
    String? date,
  }) async => post('/transactions', {
    'walletId': w['id'],
    'categoryId': await category(type),
    'title': 'Private lunch',
    'amountKhr': amount,
    'type': type,
    'date': date ?? DateTime.now().toUtc().toIso8601String(),
  });
  Future<List<Row>> wallets() async =>
      (await api.get<List<dynamic>>('/wallets')).data!.cast<Row>();

  test(
    'canonical encrypted ledger reopens with the same balances and identity',
    () async {
      final w = await wallet();
      await tx(w);
      final id = (await store.snapshot())['profile']['id'];
      final disk = await file.readAsString();
      expect(disk, isNot(contains('Private')));
      expect(disk, isNot(contains(w['id'])));
      final reopened = LocalStore(
        file: () async => file,
        key: (_) async => key,
      );
      final state = await reopened.snapshot();
      expect(state['profile']['id'], id);
      expect(state['wallets'][0]['balanceKhr'], 99000);
      expect(state['transactions'], hasLength(1));
    },
  );
  test(
    'repeated receipt saves debit the wallet once, even after reopening',
    () async {
      final w = await wallet(10000);
      final receipt = {
        'requestId': '8aae35d9-0aba-4e09-9bb0-04c7c94a2739',
        'walletId': w['id'],
        'categoryId': await category(),
        'title': 'Sample receipt',
        'amountKhr': 500,
        'type': 'expense',
        'date': '2026-12-04T00:00:00Z',
      };
      final [first, duplicate] = await Future.wait([
        post('/transactions', receipt),
        post('/transactions', receipt),
      ]);
      expect(duplicate['id'], first['id']);
      expect((await wallets()).single['balanceKhr'], 9500);

      final reopened = LocalStore(
        file: () async => file,
        key: (_) async => key,
      );
      final reopenedApi = LocalApiClient(reopened);
      final retry = await reopenedApi.post<Row>('/transactions', data: receipt);
      expect(retry.success, isTrue);
      expect(retry.data?['id'], first['id']);
      final conflict = await reopenedApi.post<Row>(
        '/transactions',
        data: {...receipt, 'amountKhr': 750},
      );
      expect(conflict.statusCode, 409);
      final state = await reopened.snapshot();
      expect(LocalLedger.transactionHistory(state), hasLength(1));
      expect(LocalLedger.rows(state, 'wallets').single['balanceKhr'], 9500);

      final separateExpense = await reopenedApi.post<Row>(
        '/transactions',
        data: {...receipt, 'requestId': '8aae35d9-0aba-4e09-9bb0-04c7c94a2740'},
      );
      expect(separateExpense.success, isTrue);
      expect(separateExpense.data?['id'], isNot(first['id']));
      expect((await wallets()).single['balanceKhr'], 9000);
    },
  );
  test(
    'tampered ciphertext and wrong keys fail without resetting data',
    () async {
      final original = await file.readAsString();
      final other = LocalStore(
        file: () async => file,
        key: (_) async => SecretKey(List.filled(32, 0)),
      );
      await expectLater(other.snapshot(), throwsA(anything));
      expect(await file.readAsString(), original);
      final envelope = jsonDecode(original) as Row;
      final bytes = base64Decode(envelope['ciphertext'] as String);
      bytes[0] ^= 1;
      envelope['ciphertext'] = base64Encode(bytes);
      await file.writeAsString(jsonEncode(envelope));
      await expectLater(store.snapshot(), throwsA(anything));
      expect(await file.readAsString(), isNot(original));
    },
  );
  test(
    'failed domain operations roll back and the queue remains usable',
    () async {
      final w = await wallet();
      final original = await file.readAsString();
      final bad = await api.post<Row>(
        '/transactions',
        data: {
          'walletId': w['id'],
          'categoryId': 'missing',
          'title': 'broken',
          'amountKhr': 500,
          'type': 'expense',
          'date': DateTime.now().toIso8601String(),
        },
      );
      expect(bad.success, false);
      expect(await file.readAsString(), original);
      await tx(w);
      expect((await wallets()).single['balanceKhr'], 99000);
    },
  );
  test('failed atomic rename leaves the previous file intact', () async {
    await Directory('${file.path}.pending').create();
    final before = await file.readAsString();
    await expectLater(
      store.transaction((s) => s['profile']['fullName'] = 'Uncommitted'),
      throwsA(anything),
    );
    expect(await file.readAsString(), before);
    await Directory('${file.path}.pending').delete();
    await wallet();
  });
  test(
    'concurrent edits and deletion reverse each current expense once',
    () async {
      final w = await wallet();
      final t = await tx(w, amount: 10000);
      final edited = {...t, 'amountKhr': 20000};
      final results = await Future.wait([
        api.patch<Row>('/transactions/${t['id']}', data: edited),
        api.delete<Row>('/transactions/${t['id']}'),
      ]);
      expect(results.every((r) => r.success), true);
      expect((await wallets()).single['balanceKhr'], 100000);
      expect((await store.snapshot())['transactions'], isEmpty);
    },
  );
  test(
    'simultaneous transfers cannot overspend or change aggregate funds',
    () async {
      final a = await wallet(1000);
      final b = await wallet(0);
      final data = {
        'fromWalletId': a['id'],
        'toWalletId': b['id'],
        'amountKhr': 800,
        'date': DateTime.now().toIso8601String(),
      };
      final results = await Future.wait([
        api.post<Row>('/transfers', data: data),
        api.post<Row>('/transfers', data: data),
      ]);
      expect(results.where((r) => r.success), hasLength(1));
      final ws = await wallets();
      expect(ws[0]['balanceKhr'], 200);
      expect(ws[1]['balanceKhr'], 800);
      expect((await store.snapshot())['transactions'], isEmpty);
    },
  );
  test(
    'moving an expense reverses the old wallet before applying the new one',
    () async {
      final a = await wallet();
      final b = await wallet();
      final t = await tx(a);
      expect(
        (await api.patch<Row>(
          '/transactions/${t['id']}',
          data: {...t, 'walletId': b['id'], 'amountKhr': 3000},
        )).success,
        true,
      );
      final ws = await wallets();
      expect(ws[0]['balanceKhr'], 100000);
      expect(ws[1]['balanceKhr'], 97000);
    },
  );
  test(
    'budget spending uses Cambodia month and upsert remains unique',
    () async {
      final w = await wallet();
      final c = await category();
      await post('/budgets', {
        'categoryId': c,
        'month': '2026-05',
        'limitKhr': 1000,
      });
      await tx(w, date: '2026-04-30T18:00:00Z', amount: 1200);
      await post('/budgets', {
        'categoryId': c,
        'month': '2026-05',
        'limitKhr': 2000,
      });
      final res = await api.get<Row>('/budgets', query: {'month': '2026-05'});
      expect(res.data!['budgets'], hasLength(1));
      expect(res.data!['budgets'][0]['spentKhr'], 1200);
      final notes = (await store.snapshot())['notifications'] as List;
      expect(notes.where((r) => r['type'] == 'budget_alert'), hasLength(1));
    },
  );
  test(
    'recurring runs serialize, post each due date once and preserve month end',
    () async {
      final w = await wallet();
      final year = DateTime.now().year - 1;
      await post('/recurring', {
        'title': 'Rent',
        'walletId': w['id'],
        'categoryId': await category(),
        'amountKhr': 100,
        'type': 'expense',
        'frequency': 'monthly',
        'nextDue': '$year-01-30T17:00:00Z',
      });
      await Future.wait([
        api.post<Row>('/recurring/run'),
        api.post<Row>('/recurring/run'),
      ]);
      final s = await store.snapshot();
      final ts = (s['transactions'] as List).cast<Row>();
      expect(ts.length, greaterThan(12));
      expect(ts.map((t) => t['date']).toSet().length, ts.length);
      for (final t in ts) {
        final d = reportingDate(DateTime.parse(t['date'] as String));
        expect(d.day, DateTime.utc(d.year, d.month + 1, 0).day);
      }
      expect(s['wallets'][0]['balanceKhr'], 100000 - ts.length * 100);
    },
  );

  test(
    'sending an unchanged due date preserves the device rule anchor',
    () async {
      final w = await wallet();
      final rule = await post('/recurring', {
        'title': 'Rent',
        'walletId': w['id'],
        'categoryId': await category(),
        'amountKhr': 100,
        'type': 'expense',
        'frequency': 'monthly',
        'nextDue': reportingMidnight(DateTime(2027, 1, 31)).toIso8601String(),
      });
      final february = reportingMidnight(DateTime(2027, 2, 28));
      await store.transaction((state) {
        LocalLedger.find(state, 'recurring', rule['id'])['nextDue'] = february
            .toIso8601String();
      });

      final edited = await api.patch<Row>(
        '/recurring/${rule['id']}',
        data: {'amountKhr': 200, 'nextDue': '2027-02-28T00:00:00+07:00'},
      );
      expect(edited.data?['anchorDay'], 31);
      final rescheduled = await api.patch<Row>(
        '/recurring/${rule['id']}',
        data: {'nextDue': '2027-03-15T00:00:00+07:00'},
      );
      expect(rescheduled.data?['anchorDay'], 15);
    },
  );

  test('device history reads more than 10,000 rows in one snapshot', () async {
    final w = await wallet();
    final template = await tx(w);
    await store.transaction((state) {
      state['transactions'] = [
        for (var i = 0; i <= 10000; i++)
          {
            ...template,
            'id': '00000000-0000-4000-8000-${i.toString().padLeft(12, '0')}',
            'date': DateTime.utc(2026, 1, 1, 0, 0, i).toIso8601String(),
          },
      ];
    });
    var reads = 0;
    final countedStore = LocalStore(
      file: () async {
        reads++;
        return file;
      },
      key: (_) async => key,
    );

    final rows = await TransactionApi(LocalApiClient(countedStore)).fetchRaw();
    expect(rows, hasLength(10001));
    expect(rows.last['date'], '2026-01-01T00:00:00.000Z');
    expect(reads, 1);
  });
  test(
    'categories, goals, notification reads and wallet ordering persist',
    () async {
      final a = await wallet();
      final b = await wallet();
      final c = await post('/categories', {
        'name': 'Hobby',
        'slug': 'hobby',
        'type': 'expense',
        'icon': 'star',
        'color': '#112233',
      });
      expect(
        (await api.patch<Row>(
          '/categories/${c['id']}',
          data: {'name': 'Craft'},
        )).success,
        true,
      );
      final g = await post('/savings-goals', {
        'name': 'Trip',
        'targetKhr': 1000,
        'savedKhr': 0,
      });
      await post('/savings-goals/${g['id']}/add-funds', {'amountKhr': 1000});
      expect((await store.snapshot())['notifications'], hasLength(2));
      expect((await api.post<Row>('/notifications/read-all')).success, true);
      expect(
        (await api.patch<List<dynamic>>(
          '/wallets/reorder',
          data: {
            'ids': [b['id'], a['id']],
          },
        )).success,
        true,
      );
      final reopened = await store.snapshot();
      expect(reopened['wallets'][0]['id'], b['id']);
      expect(reopened['savings-goals'][0]['savedKhr'], 1000);
      expect(
        (reopened['notifications'] as List).every((r) => r['read'] == true),
        true,
      );
      expect(reopened['categories'].last['name'], 'Craft');
    },
  );
  test(
    'wallets and categories referenced by finance records cannot be deleted',
    () async {
      final w = await wallet();
      final t = await tx(w);
      expect((await api.delete<Row>('/wallets/${w['id']}')).statusCode, 409);
      expect(
        (await api.delete<Row>('/categories/${t['categoryId']}')).success,
        false,
      );
      expect((await api.delete<Row>('/transactions/${t['id']}')).success, true);
      expect((await api.delete<Row>('/wallets/${w['id']}')).success, true);
    },
  );
  test(
    'backup round trip authenticates passphrase, ciphertext and schema',
    () async {
      final w = await wallet();
      await tx(w);
      const password = 'test passphrase with 30 characters';
      final backup = await LocalBackup.encode(await store.snapshot(), password);
      expect(backup, isNot(contains('Private lunch')));
      final restored = await LocalBackup.decode(backup, password);
      expect(restored['transactions'], hasLength(1));
      await expectLater(
        LocalBackup.decode(backup, 'wrong passphrase'),
        throwsA(anything),
      );
      final b = jsonDecode(backup) as Row;
      final payload = jsonDecode(b['payload'] as String) as Row;
      payload['mac'] = base64Encode(List.filled(16, 0));
      b['payload'] = jsonEncode(payload);
      await expectLater(
        LocalBackup.decode(jsonEncode(b), password),
        throwsA(anything),
      );
      restored['transactions'][0]['walletId'] = 'missing';
      final before = await file.readAsString();
      expect(() => store.restore(restored), throwsA(isA<LocalLedgerError>()));
      expect(await file.readAsString(), before);
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
  test(
    'validated restore replaces finances, keeps identity and recovers corrupted disk',
    () async {
      final imported = await store.snapshot();
      final w = await wallet();
      await tx(w);
      final id = (await store.snapshot())['profile']['id'];
      await store.restore(imported);
      expect((await wallets()), isEmpty);
      expect((await store.snapshot())['profile']['id'], id);
      await file.writeAsString('broken ciphertext');
      await expectLater(store.snapshot(), throwsA(anything));
      await store.restore(imported);
      expect((await store.snapshot())['transactions'], isEmpty);
    },
  );
  test('local caches never persist a plaintext duplicate', () async {
    await JsonCache(userId: 'local:test').writeList('ledger', [
      {'secret': 'private'},
    ]);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), isEmpty);
    expect(await JsonCache(userId: 'local:test').readList('ledger'), isNull);
  });
  test(
    'local auth restores without tokens and sign-out retains ledger and local PIN',
    () async {
      final network = _NoNetwork();
      final tokens = TokenStorage(const FlutterSecureStorage());
      final repo = AuthRepository(network, tokens, localStore: store);
      final user = await repo.useOnThisDevice(name: 'Sokha');
      await wallet();
      final lock = AppLockStorage(
        const FlutterSecureStorage(),
        prefix: 'device_',
      );
      await lock.savePin(hash: 'secret-hash', salt: 'salt');
      expect(user.isLocal, true);
      expect(await tokens.readAccessToken(), isNull);
      final boot = AuthRepository(
        network,
        TokenStorage(const FlutterSecureStorage()),
        localStore: store,
      );
      expect((await boot.restoreSession())!.id, user.id);
      await repo.logout();
      expect(await repo.restoreSession(), isNull);
      expect(await lock.isPinSet(), true);
      expect((await repo.useOnThisDevice(name: 'Other')).id, user.id);
      expect((await wallets()), hasLength(1));
      expect(network.calls, 0);
      await repo.deleteAccount('');
      expect(await lock.isPinSet(), false);
      expect((await wallets()), isEmpty);
      expect(await tokens.readLocalActive(), false);
    },
  );
  test(
    'cloud login and logout cannot replace local finances or its PIN',
    () async {
      final network = _CloudAccount();
      final c = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          cloudApiClientProvider.overrideWithValue(network),
        ],
      );
      addTearDown(c.dispose);
      final auth = c.read(authControllerProvider.notifier);
      await auth.useOnThisDevice(name: 'Local User');
      final localId = c.read(authControllerProvider).user!.id;
      await wallet();
      final pin = AppLockStorage(
        const FlutterSecureStorage(),
        prefix: 'device_',
      );
      await pin.savePin(hash: 'private-hash', salt: 'private-salt');
      await auth.logout();
      expect(
        await auth.login(
          email: 'cloud@example.com',
          password: 'cloud-password',
        ),
        true,
      );
      expect(c.read(authControllerProvider).user!.isLocal, false);
      expect(c.read(authControllerProvider).user!.id, _CloudAccount.id);
      expect(await c.read(walletsProvider.future), isEmpty);
      expect(await pin.isPinSet(), true);
      await auth.logout();
      await auth.useOnThisDevice(name: 'Local Again');
      expect(c.read(authControllerProvider).user!.id, localId);
      expect(await c.read(walletsProvider.future), hasLength(1));
      expect(await pin.isPinSet(), true);
      final calls = network.calls;
      await expectLater(
        c
            .read(authRepositoryProvider)
            .changePassword(currentPassword: 'a', newPassword: 'b'),
        throwsA(isA<AuthException>()),
      );
      expect(network.calls, calls);
    },
  );
  test('restore revision discards previously loaded local views', () async {
    final imported = await store.snapshot();
    final c = ProviderContainer(
      overrides: [localStoreProvider.overrideWithValue(store)],
    );
    addTearDown(c.dispose);
    c.read(accountSessionProvider.notifier).state =
        imported['profile']['id'] as String;
    await wallet();
    final sub = c.listen(walletsProvider, (_, _) {});
    addTearDown(sub.close);
    expect(await c.read(walletsProvider.future), hasLength(1));
    await store.restore(imported);
    c.read(accountDataRevisionProvider.notifier).state++;
    await c.pump();
    expect(c.read(walletsProvider).valueOrNull ?? [], isEmpty);
    expect(await c.read(walletsProvider.future), isEmpty);
  });
  test(
    'provider mode changes preserve auth and select isolated feature storage',
    () async {
      final network = _NoNetwork();
      final c = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          cloudApiClientProvider.overrideWithValue(network),
        ],
      );
      addTearDown(c.dispose);
      final auth = c.read(authControllerProvider.notifier);
      expect(await auth.useOnThisDevice(name: 'Sokha'), true);
      final id = c.read(authControllerProvider).user!.id;
      expect(c.read(apiClientProvider), isA<LocalApiClient>());
      await wallet();
      expect(await c.read(walletsProvider.future), hasLength(1));
      expect(identical(c.read(authControllerProvider.notifier), auth), true);
      await auth.logout();
      expect(c.read(accountSessionProvider), isNull);
      expect(c.read(apiClientProvider), same(network));
      expect(await auth.useOnThisDevice(name: 'Again'), true);
      expect(c.read(authControllerProvider).user!.id, id);
      expect(network.calls, 0);
    },
  );
}
