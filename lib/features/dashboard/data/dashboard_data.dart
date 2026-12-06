import 'package:apsara_wallet_mobile/core/utils/reporting_period.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:apsara_wallet_mobile/core/enums/transaction_enum.dart';
import 'package:apsara_wallet_mobile/features/transactions/data/transaction_record.dart';
import 'package:apsara_wallet_mobile/l10n/generated/app_localizations.dart';

/// View models for the dashboard, built from the live wallets and ledger by
/// [DashboardData.fromLedger], plus the KHR/USD formatters the widgets share.

final NumberFormat _khrFormat = NumberFormat.decimalPattern('en_US');
final NumberFormat _usdFormat = NumberFormat('#,##0.00', 'en_US');

/// `2584300` -> `"2,584,300"`.
String formatKhr(num value) => _khrFormat.format(value);

/// `645.2` -> `"645.20"`.
String formatUsd(num value) => _usdFormat.format(value);

/// A single row in the recent-transactions list.
class DashboardTransaction {
  const DashboardTransaction({
    required this.title,
    required this.time,
    required this.amountKhr,
    required this.type,
    required this.icon,
    required this.tint,
    this.id,
  });

  /// Matches a [TransactionRecord.id] in the history sample so a tap on the
  /// dashboard opens the same detail; null rows are non-navigable.
  final String? id;

  final String title;
  final String time;
  final int amountKhr;
  final ETransactionType type;
  final IconData icon;

  /// Brand-ish accent used for the leading icon tile.
  final Color tint;

  bool get isIncome => type == ETransactionType.income;
}

/// Everything the dashboard renders, gathered in one place.
class DashboardData {
  const DashboardData({
    required this.userName,
    required this.balanceKhr,
    required this.balanceUsd,
    required this.monthLabel,
    required this.monthIncomeKhr,
    required this.monthExpenseKhr,
    required this.budgetKhr,
    required this.budgetSpentKhr,
    required this.transactions,
  });

  final String userName;
  final int balanceKhr;
  final double balanceUsd;

  final String monthLabel;
  final int monthIncomeKhr;
  final int monthExpenseKhr;
  final int budgetKhr;

  final int budgetSpentKhr;

  bool get hasBudget => budgetKhr > 0;
  int get budgetRemainingKhr => budgetKhr - budgetSpentKhr;
  int get netCashFlowKhr => monthIncomeKhr - monthExpenseKhr;
  double get budgetUsedFraction =>
      hasBudget ? (budgetSpentKhr / budgetKhr).clamp(0.0, 1.0) : 0;

  final List<DashboardTransaction> transactions;

  /// Derives the whole dashboard from the live ledger — the single source of
  /// truth. [balanceKhr]/[balanceUsd] come from the wallet totals; the month
  /// figures and recent list are computed from [ledger] (newest-first).
  ///
  /// The current month follows the Cambodia calendar and the supplied clock.
  /// [budgetKhr] and [budgetSpentKhr] cover the categories with a budget.
  /// Day labels in the recent list are relative to [now].
  factory DashboardData.fromLedger({
    required List<TransactionRecord> ledger,
    required int balanceKhr,
    required double balanceUsd,
    required AppLocalizations l10n,
    required String localeTag,
    required DateTime now,
    int budgetKhr = 0,
    int budgetSpentKhr = 0,
    String userName = 'Sokunthea',
    int recentCount = 4,
  }) {
    final monthStart = reportingDate(now);
    bool inMonth(DateTime d) => reportingMonth(d) == reportingMonth(now);

    final monthTxs = ledger.where((t) => inMonth(t.date));
    final incomeKhr = monthTxs
        .where((t) => t.isIncome)
        .fold<int>(0, (s, t) => s + t.amountKhr);
    final expenseKhr = monthTxs
        .where((t) => !t.isIncome)
        .fold<int>(0, (s, t) => s + t.amountKhr);

    final recent = ledger
        .take(recentCount)
        .map(
          (t) => DashboardTransaction(
            id: t.id,
            title: t.title,
            time:
                '${transactionGroupLabel(l10n, localeTag, t.date, now)}'
                ', ${t.timeLabel(localeTag)}',
            amountKhr: t.amountKhr,
            type: t.type,
            icon: t.category.icon,
            tint: t.category.color,
          ),
        )
        .toList();

    return DashboardData(
      userName: userName,
      balanceKhr: balanceKhr,
      balanceUsd: balanceUsd,
      monthLabel: DateFormat.yMMMM(localeTag).format(monthStart),
      monthIncomeKhr: incomeKhr,
      monthExpenseKhr: expenseKhr,
      budgetKhr: budgetKhr,
      budgetSpentKhr: budgetSpentKhr,
      transactions: recent,
    );
  }
}
