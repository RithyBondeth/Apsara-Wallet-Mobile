import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:apsara_wallet_mobile/core/enums/currency_enum.dart';
import 'package:apsara_wallet_mobile/core/enums/transaction_enum.dart';
import 'package:apsara_wallet_mobile/core/providers/account_session_provider.dart';
import 'package:apsara_wallet_mobile/core/providers/currency_provider.dart';
import 'package:apsara_wallet_mobile/features/home_widget/home_widget_display.dart';
import 'package:apsara_wallet_mobile/features/transactions/data/transaction_categories.dart';
import 'package:apsara_wallet_mobile/features/transactions/data/transaction_providers.dart';
import 'package:apsara_wallet_mobile/features/transactions/data/transaction_record.dart';
import 'package:apsara_wallet_mobile/features/wallets/data/wallet_providers.dart';

import 'support/ledger_overrides.dart';

const _account = 'sample-user';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  ProviderContainer open({List<TransactionRecord>? transactions}) {
    final container = ProviderContainer(
      overrides: [
        ...sampleLedgerOverrides(transactions: transactions),
        accountSessionProvider.overrideWith((ref) => _account),
        homeWidgetMonthProvider.overrideWith(
          (ref) => DateTime.utc(2026, 12, 10),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Future<void> choose(
    ProviderContainer container,
    HomeWidgetDisplay display,
  ) async {
    await saveHomeWidgetDisplay(_account, display);
    container.invalidate(homeWidgetDisplayProvider(_account));
    await container.read(homeWidgetDisplayProvider(_account).future);
  }

  test('amounts are hidden by default and cleared on account change', () async {
    final container = open();
    expect(
      await container.read(homeWidgetDisplayProvider(_account).future),
      hiddenWidgetAmount,
    );
    expect(container.read(homeWidgetSnapshotProvider), isNull);

    await choose(container, (
      metric: HomeWidgetMetric.totalBalance,
      walletId: null,
    ));
    await container.read(walletsProvider.future);
    expect(container.read(homeWidgetSnapshotProvider)?.amount, 'KHR 2,584,300');

    container.read(accountSessionProvider.notifier).state = 'another-account';
    expect(container.read(homeWidgetSnapshotProvider), isNull);
    expect(
      await container.read(homeWidgetDisplayProvider('another-account').future),
      hiddenWidgetAmount,
    );

    container.read(accountSessionProvider.notifier).state = null;
    expect(container.read(homeWidgetSnapshotProvider), isNull);
  });

  test('a selected wallet uses its own balance and the app currency', () async {
    final container = open();
    await choose(container, (
      metric: HomeWidgetMetric.wallet,
      walletId: 'fixture-ABA Bank',
    ));
    await container.read(walletsProvider.future);
    await container.read(currencyProvider.notifier).set(ECurrencyType.usd);
    expect(container.read(homeWidgetSnapshotProvider), (
      label: 'ABA Bank',
      amount: '\$304.88',
      expiresAt: null,
    ));

    await choose(container, (
      metric: HomeWidgetMetric.wallet,
      walletId: 'deleted-wallet',
    ));
    expect(container.read(homeWidgetSnapshotProvider), isNull);
  });

  test(
    'monthly spending counts only expenses in the Cambodia calendar month',
    () async {
      TransactionRecord entry(
        DateTime date,
        int amount, {
        bool income = false,
      }) => TransactionRecord(
        id: '$amount',
        title: 'Test',
        category: expenseCategories.first,
        walletName: 'ABA Bank',
        date: date,
        amountKhr: amount,
        type: income ? ETransactionType.income : ETransactionType.expense,
      );
      final container = open(
        transactions: [
          entry(DateTime.utc(2026, 11, 30, 16, 59), 900),
          entry(DateTime.utc(2026, 11, 30, 17), 1200),
          entry(DateTime.utc(2026, 12, 5), 2300),
          entry(DateTime.utc(2026, 12, 5), 14000, income: true),
          entry(DateTime.utc(2026, 12, 31, 17), 700),
        ],
      );
      await choose(container, (
        metric: HomeWidgetMetric.monthlySpending,
        walletId: null,
      ));
      await container.read(transactionsProvider.future);
      expect(container.read(homeWidgetSnapshotProvider), (
        label: 'This month’s spending',
        amount: 'KHR 3,500',
        expiresAt: DateTime.utc(2026, 12, 31, 17).millisecondsSinceEpoch,
      ));
      await choose(container, hiddenWidgetAmount);
      expect(container.read(homeWidgetSnapshotProvider), isNull);
    },
  );
}
