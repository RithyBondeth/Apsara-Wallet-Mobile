import 'package:intl/date_symbol_data_local.dart';
import 'package:apsara_wallet_mobile/core/providers/fx_rate_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:apsara_wallet_mobile/core/enums/currency_enum.dart';
import 'package:apsara_wallet_mobile/core/enums/transaction_enum.dart';
import 'package:apsara_wallet_mobile/core/networks/api_client.dart';
import 'package:apsara_wallet_mobile/core/providers/now_provider.dart';
import 'package:apsara_wallet_mobile/core/utils/currency_converter.dart';
import 'package:apsara_wallet_mobile/core/utils/reporting_period.dart';
import 'package:apsara_wallet_mobile/features/analytics/data/analytics_data.dart';
import 'package:apsara_wallet_mobile/features/budget/data/budget_api.dart';
import 'package:apsara_wallet_mobile/features/budget/data/budget_providers.dart';
import 'package:apsara_wallet_mobile/features/categories/data/category_api.dart';
import 'package:apsara_wallet_mobile/features/dashboard/data/dashboard_data.dart';
import 'package:apsara_wallet_mobile/features/insights/data/insights_engine.dart';
import 'package:apsara_wallet_mobile/features/transactions/data/transaction_api.dart';
import 'package:apsara_wallet_mobile/features/transactions/data/transaction_categories.dart';
import 'package:apsara_wallet_mobile/features/transactions/data/transaction_providers.dart';
import 'package:apsara_wallet_mobile/features/transactions/data/transaction_record.dart';
import 'package:apsara_wallet_mobile/features/wallets/data/wallet_api.dart';
import 'package:apsara_wallet_mobile/features/wallets/data/wallet_providers.dart';
import 'package:apsara_wallet_mobile/l10n/generated/app_localizations_en.dart';

class _Categories extends CategoryApi {
  _Categories() : super(ApiClient(Dio()));
  @override
  Future<List<dynamic>> fetchRaw() async => [
    {
      'id': 'food-uuid',
      'slug': 'food',
      'name': 'Food',
      'type': 'expense',
      'isSystem': true,
    },
    {
      'id': 'school-uuid',
      'slug': 'school',
      'name': 'School expenses',
      'type': 'expense',
      'isSystem': false,
      'color': '#134E4A',
    },
  ];
}

class _Wallets extends WalletApi {
  _Wallets() : super(ApiClient(Dio()));
  @override
  Future<List<dynamic>> fetchRaw() async => [
    {'id': 'w1', 'name': 'Same', 'kind': 'cash', 'balanceKhr': 1000},
    {'id': 'w2', 'name': 'Same', 'kind': 'cash', 'balanceKhr': 2000},
  ];
}

class _Budget extends BudgetApi {
  _Budget({this.categoryId = 'food-uuid'}) : super(ApiClient(Dio()));
  final String categoryId;
  int spent = 0;
  bool offline = false;
  @override
  Future<List<dynamic>> fetchRaw(String month) async {
    if (offline) throw Exception('offline');
    return [
      {
        'id': 'b1',
        'categoryId': categoryId,
        'month': month,
        'limitKhr': 1000,
        'spentKhr': spent,
      },
    ];
  }
}

class _Transactions extends TransactionApi {
  _Transactions(this.budget) : super(ApiClient(Dio()));
  final _Budget budget;
  String? selectedWallet;
  @override
  Future<List<dynamic>> fetchRaw() async => [];
  @override
  Future<bool> create({
    String? requestId,
    required String title,
    required String walletId,
    required String categoryId,
    required int amountKhr,
    required ETransactionType type,
    required DateTime date,
    String? note,
  }) async {
    selectedWallet = walletId;
    budget.spent += amountKhr;
    return true;
  }
}

TransactionRecord expense(String date, int amount, {String walletId = 'w2'}) =>
    TransactionRecord(
      id: date,
      title: 'Expense',
      category: expenseCategories.first,
      walletName: 'Same',
      walletId: walletId,
      date: DateTime.parse(date),
      amountKhr: amount,
      type: ETransactionType.expense,
    );

void main() {
  setUpAll(() => initializeDateFormatting());
  final l10n = AppLocalizationsEn();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('USD booking and display round-trip at the same selected rate', () {
    final khr = CurrencyConverter.toKhr(
      12.50,
      ECurrencyType.usd,
      khrPerUsd: 4000,
    );
    expect(khr, 50000);
    expect(CurrencyConverter.khrToUsd(khr, rate: 4000), 12.50);
    expect(
      CurrencyConverter.toKhr(123, ECurrencyType.khr, khrPerUsd: 4000),
      123,
    );
  });

  test('Cambodia reporting crosses months seven hours before UTC', () {
    expect(reportingMonth(DateTime.parse('2026-10-31T16:59:59Z')), '2026-10');
    expect(reportingMonth(DateTime.parse('2026-10-31T17:00:00Z')), '2026-11');
  });

  test(
    'dashboard, insights and analytics agree at the Cambodia month boundary',
    () {
      final ledger = [
        expense('2026-10-31T17:00:00Z', 20),
        expense('2026-10-31T16:59:59Z', 10),
      ];
      final now = DateTime.parse('2026-10-31T18:00:00Z');
      final dashboard = DashboardData.fromLedger(
        ledger: ledger,
        balanceKhr: 0,
        balanceUsd: 0,
        l10n: l10n,
        localeTag: 'en',
        now: now,
      );
      final insights = InsightsEngine.analyse(ledger, now: now);
      final analytics = AnalyticsData.fromLedger(
        ledger: ledger,
        anchor: DateTime.utc(2026, 11),
        range: AnalyticsRange.month,
        l10n: l10n,
        localeTag: 'en',
      );
      expect(dashboard.monthExpenseKhr, 20);
      expect(insights.headline!.amountKhr, 20);
      expect(analytics.totalExpenseKhr, 20);
      expect(analytics.dailyTrend.first, 20);
    },
  );

  test(
    'an inactive ledger does not show old spending as the current month',
    () {
      final ledger = [expense('2026-10-15T12:00:00Z', 100)];
      final now = DateTime.parse('2026-11-15T12:00:00Z');
      expect(InsightsEngine.analyse(ledger, now: now).hasEnoughData, isFalse);
      final dashboard = DashboardData.fromLedger(
        ledger: ledger,
        balanceKhr: 500,
        balanceUsd: 0,
        l10n: l10n,
        localeTag: 'en',
        now: now,
      );
      expect(dashboard.monthExpenseKhr, 0);
      expect(dashboard.balanceKhr, 500);
    },
  );

  test(
    'duplicate wallet names retain distinct balances and save by UUID',
    () async {
      final budget = _Budget();
      final transactions = _Transactions(budget);
      final c = ProviderContainer(
        overrides: [
          fxRateProvider.overrideWith(
            (ref) async => const FxRate(khrPerUsd: 4000),
          ),
          walletApiProvider.overrideWithValue(_Wallets()),
          categoryApiProvider.overrideWithValue(_Categories()),
          transactionApiProvider.overrideWithValue(transactions),
          budgetApiProvider.overrideWithValue(budget),
        ],
      );
      addTearDown(c.dispose);
      await c.read(walletsProvider.future);
      final balances = c.read(walletBalancesProvider);
      expect(balances['w1']!.khr, 1000);
      expect(balances['w2']!.khr, 2000);
      await c
          .read(transactionsProvider.notifier)
          .add(expense('2026-11-15T12:00:00Z', 50));
      expect(transactions.selectedWallet, 'w2');
    },
  );

  test('transaction changes invalidate a loaded budget total', () async {
    final budget = _Budget();
    final c = ProviderContainer(
      overrides: [
        fxRateProvider.overrideWith(
          (ref) async => const FxRate(khrPerUsd: 4000),
        ),
        walletApiProvider.overrideWithValue(_Wallets()),
        categoryApiProvider.overrideWithValue(_Categories()),
        transactionApiProvider.overrideWithValue(_Transactions(budget)),
        budgetApiProvider.overrideWithValue(budget),
      ],
    );
    addTearDown(c.dispose);
    final subscription = c.listen(budgetDataProvider, (_, _) {});
    addTearDown(subscription.close);
    expect((await c.read(budgetDataProvider.future)).spentKhr, 0);
    await c
        .read(transactionsProvider.notifier)
        .add(expense('2026-11-15T12:00:00Z', 50));
    expect((await c.read(budgetDataProvider.future)).spentKhr, 50);
  });

  test('a custom budget uses the ledger category name and color', () async {
    final c = ProviderContainer(
      overrides: [
        categoryApiProvider.overrideWithValue(_Categories()),
        budgetApiProvider.overrideWithValue(_Budget(categoryId: 'school-uuid')),
      ],
    );
    addTearDown(c.dispose);
    final ledgerCategory = (await c.read(
      userCategoriesProvider.future,
    )).expense.single;
    final budgetCategory = (await c.read(
      budgetDataProvider.future,
    )).categories.single.category;
    expect(budgetCategory.labelOf(l10n), 'School expenses');
    expect(budgetCategory.color, ledgerCategory.color);
    expect(budgetCategory.id, ledgerCategory.id);
  });

  test('offline budget snapshots never cross reporting months', () async {
    var now = DateTime.utc(2026, 10, 15);
    final budget = _Budget()..spent = 100;
    final c = ProviderContainer(
      overrides: [
        categoryApiProvider.overrideWithValue(_Categories()),
        budgetApiProvider.overrideWithValue(budget),
        nowProvider.overrideWith((ref) => now),
      ],
    );
    addTearDown(c.dispose);
    expect((await c.read(budgetDataProvider.future)).spentKhr, 100);
    budget.offline = true;
    now = DateTime.utc(2026, 11, 15);
    c.invalidate(nowProvider);
    expect((await c.read(budgetDataProvider.future)).spentKhr, 0);
  });
}
