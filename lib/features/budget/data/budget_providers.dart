import 'package:apsara_wallet_mobile/core/utils/reporting_period.dart';
import 'package:apsara_wallet_mobile/core/providers/account_session_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:apsara_wallet_mobile/core/providers/now_provider.dart';
import 'package:apsara_wallet_mobile/core/providers/offline_status_provider.dart';
import 'package:apsara_wallet_mobile/core/storages/json_cache.dart';
import 'package:apsara_wallet_mobile/core/storages/storage_keys.dart';
import 'package:apsara_wallet_mobile/features/budget/data/budget_api.dart';
import 'package:apsara_wallet_mobile/features/budget/data/budget_data.dart';
import 'package:apsara_wallet_mobile/features/categories/data/category_api.dart';
import 'package:apsara_wallet_mobile/features/transactions/data/transaction_categories.dart';
import 'package:apsara_wallet_mobile/core/providers/locale_provider.dart';

/// The budget month ("YYYY-MM"), derived from the app clock (overridable in
/// tests via [nowProvider]).
final budgetMonthProvider = Provider<String>((ref) {
  return reportingMonth(ref.watch(nowProvider));
});

/// The user's per-category budgets for the current month, API-backed. Add/edit
/// (upsert) and delete flow through the backend and refresh so the Budget
/// screen and the dashboard bar stay in sync.
class BudgetNotifier extends AsyncNotifier<BudgetData> {
  BudgetApi get _api => ref.read(budgetApiProvider);

  List<ApiBudget> _raw = const [];

  @override
  Future<BudgetData> build() async {
    watchAccountData(
      ref,
      () => state = AsyncData(
        BudgetData(
          monthLabel: '',
          totalBudgetKhr: 0,
          spentKhr: 0,
          categories: [],
        ),
      ),
    );
    final markOffline = deferredOfflineMarker(ref, 'budget');
    final cache = ref.watch(jsonCacheProvider);
    final month = ref.watch(budgetMonthProvider);
    final api = ref.watch(budgetApiProvider);
    final locale = ref.watch(localeProvider).locale.toString();
    final indexFuture = ref.watch(categoryIndexProvider.future);
    final userCategoriesFuture = ref.watch(userCategoriesProvider.future);
    final index = await indexFuture;
    final userCategories = await userCategoriesFuture;
    final customExpenses = {for (final c in userCategories.expense) c.id: c};

    // Live fetch → cache; on failure serve the last good snapshot (stale) if
    // present, else rethrow so the Budget screen can retry.
    List<dynamic> raw;
    try {
      raw = await api.fetchRaw(month);
      await cache.writeList('${StorageKeys.cachedBudget}:$month', raw);
      markOffline(false);
    } catch (e) {
      final cached = await cache.readList('${StorageKeys.cachedBudget}:$month');
      if (cached == null) {
        // With no snapshot, degrade to an empty budget.
        markOffline(false);
        raw = const [];
      } else {
        raw = cached;
        markOffline(true);
      }
    }
    final apiBudgets = raw
        .map((e) => ApiBudget.fromJson(e as Map<String, dynamic>))
        .toList();
    _raw = apiBudgets;

    final categories = apiBudgets.map((budget) {
      final slug = index.slugForUuid(budget.categoryId) ?? '';
      return CategoryBudget(
        category: customExpenses[slug] ?? categoryById(slug),
        limitKhr: budget.limitKhr,
        spentKhr: budget.spentKhr,
      );
    }).toList();

    return BudgetData(
      monthLabel: DateFormat.yMMMM(locale).format(DateTime.parse('$month-01')),
      totalBudgetKhr: categories.fold<int>(0, (s, c) => s + c.limitKhr),
      spentKhr: categories.fold<int>(0, (s, c) => s + c.spentKhr),
      categories: categories,
    );
  }

  /// Create or update the budget for [category] this month.
  Future<void> setBudget(TxCategory category, int limitKhr) async {
    final index = await ref.read(categoryIndexProvider.future);
    final uuid = index.uuidForSlug(category.id);
    if (uuid == null) throw StateError('category-map-failed');
    final ok = await _api.upsert(
      categoryId: uuid,
      month: ref.read(budgetMonthProvider),
      limitKhr: limitKhr,
    );
    if (!ok) throw StateError('budget-upsert-failed');
    await _reload();
  }

  /// Deletes [category]'s budget for this month (no-op if none set).
  Future<void> removeBudget(TxCategory category) async {
    final index = await ref.read(categoryIndexProvider.future);
    final uuid = index.uuidForSlug(category.id);
    final match = _raw.where((b) => b.categoryId == uuid);
    if (match.isEmpty) return;
    await _api.delete(match.first.id);
    await _reload();
  }

  Future<void> _reload() async {
    ref.invalidateSelf();
    await future;
  }
}

final budgetDataProvider = AsyncNotifierProvider<BudgetNotifier, BudgetData>(
  BudgetNotifier.new,
);

/// This month's total budget (sum of category limits), for the dashboard bar.
/// 0 when the user hasn't set any budget yet.
final monthlyBudgetTotalProvider = Provider<int>((ref) {
  return ref.watch(budgetDataProvider).valueOrNull?.totalBudgetKhr ?? 0;
});
