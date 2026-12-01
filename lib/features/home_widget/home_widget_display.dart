import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:apsara_wallet_mobile/core/providers/account_session_provider.dart';
import 'package:apsara_wallet_mobile/core/providers/locale_provider.dart';
import 'package:apsara_wallet_mobile/core/providers/money_format_provider.dart';
import 'package:apsara_wallet_mobile/core/utils/reporting_period.dart';
import 'package:apsara_wallet_mobile/features/auth/application/auth_controller.dart';
import 'package:apsara_wallet_mobile/features/transactions/data/transaction_providers.dart';
import 'package:apsara_wallet_mobile/features/wallets/data/wallet_providers.dart';
import 'package:apsara_wallet_mobile/l10n/generated/app_localizations.dart';

const homeWidgetChannel = MethodChannel('apsara/home_widget');

bool get supportsHomeWidget =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

enum HomeWidgetMetric {
  hidden,
  totalBalance,
  wallet,
  monthlySpending;

  String label(AppLocalizations l10n) => switch (this) {
    hidden => l10n.settingsWidgetNoAmount,
    totalBalance => l10n.dashboardTotalBalance,
    wallet => l10n.settingsWidgetWalletBalance,
    monthlySpending => l10n.settingsWidgetMonthlySpending,
  };
}

typedef HomeWidgetDisplay = ({HomeWidgetMetric metric, String? walletId});
typedef HomeWidgetSnapshot = ({String label, String amount, int? expiresAt});

const hiddenWidgetAmount = (metric: HomeWidgetMetric.hidden, walletId: null);

String _displayKey(String accountId) => 'home_widget_amount.$accountId';

final homeWidgetDisplayProvider =
    FutureProvider.family<HomeWidgetDisplay, String>((ref, accountId) async {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(_displayKey(accountId));
      if (stored == HomeWidgetMetric.totalBalance.name) {
        return (metric: HomeWidgetMetric.totalBalance, walletId: null);
      }
      if (stored == HomeWidgetMetric.monthlySpending.name) {
        return (metric: HomeWidgetMetric.monthlySpending, walletId: null);
      }
      const walletPrefix = 'wallet:';
      if (stored != null &&
          stored.startsWith(walletPrefix) &&
          stored.length > walletPrefix.length) {
        return (
          metric: HomeWidgetMetric.wallet,
          walletId: stored.substring(walletPrefix.length),
        );
      }
      return hiddenWidgetAmount;
    });

Future<void> saveHomeWidgetDisplay(
  String accountId,
  HomeWidgetDisplay display,
) async {
  final prefs = await SharedPreferences.getInstance();
  final key = _displayKey(accountId);
  final saved = switch (display) {
    (metric: HomeWidgetMetric.hidden, walletId: _) => await prefs.remove(key),
    (metric: HomeWidgetMetric.wallet, walletId: final String id) =>
      await prefs.setString(key, 'wallet:$id'),
    (metric: HomeWidgetMetric.wallet, walletId: null) => false,
    _ => await prefs.setString(key, display.metric.name),
  };
  if (!saved) throw StateError('home-widget-preference-write-failed');
}

DateTime _nextReportingMonth(DateTime now) {
  final date = reportingDate(now);
  return DateTime.utc(
    date.year,
    date.month + 1,
  ).subtract(const Duration(hours: 7));
}

final homeWidgetMonthProvider = Provider.autoDispose<DateTime>((ref) {
  final now = DateTime.now();
  final timer = Timer(
    _nextReportingMonth(now).difference(now),
    ref.invalidateSelf,
  );
  ref.onDispose(timer.cancel);
  return now;
});

final homeWidgetSnapshotProvider = Provider<HomeWidgetSnapshot?>((ref) {
  final accountId = ref.watch(accountSessionProvider);
  final auth = ref.watch(authControllerProvider);
  if (accountId == null ||
      !auth.isAuthenticated ||
      auth.user?.id != accountId) {
    return null;
  }
  final settings = ref.watch(homeWidgetDisplayProvider(accountId));
  final display = settings.isLoading ? null : settings.asData?.value;
  if (display == null || display.metric == HomeWidgetMetric.hidden) return null;

  final l10n = lookupAppLocalizations(ref.watch(localeProvider).locale);
  var label = display.metric.label(l10n);
  int? amountKhr;
  int? expiresAt;

  if (display.metric == HomeWidgetMetric.monthlySpending) {
    final transactions = ref.watch(transactionsProvider).asData?.value;
    if (transactions == null) return null;
    final now = ref.watch(homeWidgetMonthProvider);
    final month = reportingMonth(now);
    amountKhr = transactions
        .where((tx) => !tx.isIncome && reportingMonth(tx.date) == month)
        .fold<int>(0, (total, tx) => total + tx.amountKhr);
    expiresAt = _nextReportingMonth(now).millisecondsSinceEpoch;
  } else {
    final wallets = ref.watch(walletsProvider).asData?.value;
    if (wallets == null) return null;
    if (display.metric == HomeWidgetMetric.totalBalance) {
      amountKhr = ref.watch(walletsTotalProvider).khr;
    } else {
      final wallet = wallets
          .where((wallet) => wallet.id == display.walletId)
          .firstOrNull;
      if (wallet == null) return null;
      label = wallet.name;
      amountKhr = wallet.balanceKhr;
    }
  }

  return (
    label: label,
    amount: ref.watch(moneyFormatterProvider).format(amountKhr),
    expiresAt: expiresAt,
  );
});

Future<void> publishHomeWidgetSnapshot(HomeWidgetSnapshot? snapshot) async {
  try {
    await homeWidgetChannel.invokeMethod<void>(
      'updateDisplay',
      snapshot == null
          ? null
          : {
              'label': snapshot.label,
              'amount': snapshot.amount,
              'expiresAt': ?snapshot.expiresAt,
            },
    );
  } on MissingPluginException {
    // The native channel is absent in Dart-only tests.
  } on PlatformException catch (error) {
    debugPrint('Home widget update failed: ${error.code}');
  }
}
