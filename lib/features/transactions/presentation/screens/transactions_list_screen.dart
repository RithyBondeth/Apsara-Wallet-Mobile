import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:apsara_wallet_mobile/core/enums/transaction_enum.dart';
import 'package:apsara_wallet_mobile/core/extensions/buildcontext_extension.dart';
import 'package:apsara_wallet_mobile/core/providers/money_format_provider.dart';
import 'package:apsara_wallet_mobile/core/providers/now_provider.dart';
import 'package:apsara_wallet_mobile/shared/widgets/feedback/error_retry_state.dart';
import 'package:apsara_wallet_mobile/shared/widgets/feedback/offline_banner.dart';
import 'package:apsara_wallet_mobile/core/themes/app_colors.dart';
import 'package:apsara_wallet_mobile/core/themes/app_durations.dart';
import 'package:apsara_wallet_mobile/core/themes/app_font.dart';
import 'package:apsara_wallet_mobile/core/themes/app_radius.dart';
import 'package:apsara_wallet_mobile/core/themes/app_spacing.dart';
import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'package:apsara_wallet_mobile/features/categories/data/category_api.dart';
import 'package:apsara_wallet_mobile/features/transactions/data/transaction_categories.dart';
import 'package:apsara_wallet_mobile/features/transactions/data/transaction_record.dart';
import 'package:apsara_wallet_mobile/features/transactions/data/transaction_providers.dart';
import 'package:apsara_wallet_mobile/features/transactions/data/transactions_csv.dart';
import 'package:apsara_wallet_mobile/routes/app_routes.dart';
import 'package:apsara_wallet_mobile/shared/widgets/buttons/primary_button.dart';
import 'package:apsara_wallet_mobile/shared/widgets/motion/fade_slide_in.dart';
import 'package:apsara_wallet_mobile/shared/widgets/motion/press_scale.dart';

/// The full transaction history reached from the dashboard "See All":
/// searchable, filterable by type, grouped by day, and backed by the live
/// [transactionsProvider] (SQLite). Tapping a row opens its detail.
@RoutePage()
class TransactionsListScreen extends ConsumerStatefulWidget {
  const TransactionsListScreen({super.key});

  @override
  ConsumerState<TransactionsListScreen> createState() =>
      _TransactionsListScreenState();
}

class _TransactionsListScreenState extends ConsumerState<TransactionsListScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..forward();

  final TextEditingController _search = TextEditingController();

  /// null = All; otherwise the single type shown.
  ETransactionType? _filter;

  /// Advanced filters (from the filter sheet). Null = unset.
  TxCategory? _category;
  DateTime? _from;
  DateTime? _to;

  bool get _hasAdvancedFilters =>
      _category != null || _from != null || _to != null;

  @override
  void dispose() {
    _intro.dispose();
    _search.dispose();
    super.dispose();
  }

  List<TransactionRecord> _filtered(List<TransactionRecord> all) {
    final q = _search.text.trim().toLowerCase();
    // Inclusive end-of-day so a "to" date includes that whole day.
    final toEnd = _to == null
        ? null
        : DateTime(_to!.year, _to!.month, _to!.day, 23, 59, 59);
    return all.where((t) {
      if (_filter != null && t.type != _filter) return false;
      if (_category != null && t.category.id != _category!.id) return false;
      if (_from != null && t.date.isBefore(_from!)) return false;
      if (toEnd != null && t.date.isAfter(toEnd)) return false;
      if (q.isEmpty) return true;
      return t.title.toLowerCase().contains(q) ||
          t.category.labelOf(context.l10n).toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _openFilters() async {
    final result = await showModalBottomSheet<_TxFilters>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.xxl),
        ),
      ),
      builder: (_) => _FiltersSheet(category: _category, from: _from, to: _to),
    );
    if (result == null || !mounted) return;
    setState(() {
      _category = result.category;
      _from = result.from;
      _to = result.to;
    });
  }

  /// Exports the currently-filtered list as a CSV via the OS share sheet.
  Future<void> _export() async {
    final l10n = context.l10n;
    final localeTag = Localizations.localeOf(context).toString();
    final items = _filtered(
      ref.read(transactionsProvider).valueOrNull ?? const [],
    );
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(l10n.txExportEmpty),
        ),
      );
      return;
    }
    final csv = buildTransactionsCsv(
      txns: items,
      categoryLabel: (c) => c.labelOf(l10n),
      typeLabel: (t) => t == ETransactionType.income
          ? l10n.dashboardIncome
          : l10n.dashboardExpense,
      localeTag: localeTag,
    );
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/apsara_transactions.csv');
      await file.writeAsString(csv);
      await Share.shareXFiles([
        XFile(file.path, mimeType: 'text/csv', name: 'apsara_transactions.csv'),
      ], subject: l10n.txExport);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(l10n.txExportFailed),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final localeTag = Localizations.localeOf(context).toString();
    final bottomSafe = MediaQuery.of(context).padding.bottom;
    final txAsync = ref.watch(transactionsProvider);
    final all = txAsync.valueOrNull ?? const <TransactionRecord>[];
    final loading = txAsync.isLoading && all.isEmpty;
    final showError = txAsync.hasError && all.isEmpty;
    final items = _filtered(all);
    final now = ref.watch(nowProvider);

    final rows = <({int index, String? heading})>[];
    String? lastGroup;
    for (var i = 0; i < items.length; i++) {
      final t = items[i];
      final group = transactionGroupLabel(l10n, localeTag, t.date, now);
      if (group != lastGroup) {
        rows.add((index: i, heading: group));
        lastGroup = group;
      }
      rows.add((index: i, heading: null));
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              FadeSlideIn(
                controller: _intro,
                start: 0.0,
                end: 0.4,
                offset: const Offset(0, 10),
                child: _AppBar(
                  title: l10n.txListTitle,
                  filtersActive: _hasAdvancedFilters,
                  onFilters: _openFilters,
                  onExport: _export,
                ),
              ),
              const OfflineBanner(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
                child: Column(
                  children: [
                    FadeSlideIn(
                      controller: _intro,
                      start: 0.06,
                      end: 0.45,
                      child: _SearchField(
                        controller: _search,
                        hint: l10n.txSearchHint,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    FadeSlideIn(
                      controller: _intro,
                      start: 0.12,
                      end: 0.52,
                      child: _FilterRow(
                        selected: _filter,
                        onChanged: (f) => setState(() => _filter = f),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Expanded(
                child: showError
                    ? ErrorRetryState(
                        onRetry: () => ref.invalidate(transactionsProvider),
                      )
                    : loading
                    ? const Center(child: CircularProgressIndicator())
                    : items.isEmpty
                    ? _EmptyState(
                        title: l10n.txEmptyTitle,
                        body: l10n.txEmptyBody,
                      )
                    : ListView.builder(
                        physics: const BouncingScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(
                          AppSpacing.xxl,
                          AppSpacing.sm,
                          AppSpacing.xxl,
                          bottomSafe + AppSpacing.xxxl,
                        ),
                        itemCount: rows.length,
                        itemBuilder: (_, i) {
                          final row = rows[i];
                          final heading = row.heading;
                          if (heading != null) {
                            return _sectionHeader(
                              heading,
                              topPad: row.index > 0,
                            );
                          }
                          final t = items[row.index];
                          final step = (0.1 + row.index * 0.05).clamp(
                            0.0,
                            0.55,
                          );
                          return FadeSlideIn(
                            controller: _intro,
                            start: step,
                            end: (step + 0.45).clamp(0.0, 1.0),
                            offset: const Offset(0, 12),
                            child: _TxTile(
                              record: t,
                              localeTag: localeTag,
                              onTap: () => context.router.push(
                                TransactionDetailRoute(id: t.id),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionHeader(String label, {required bool topPad}) {
    return Padding(
      padding: EdgeInsets.only(
        top: topPad ? AppSpacing.xl : AppSpacing.sm,
        bottom: AppSpacing.md,
        left: AppSpacing.xs,
      ),
      child: Text(
        label,
        style: AppFont.labelMedium.copyWith(
          color: AppColors.textMuted,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _AppBar extends StatelessWidget {
  const _AppBar({
    required this.title,
    required this.filtersActive,
    required this.onFilters,
    required this.onExport,
  });

  final String title;
  final bool filtersActive;
  final VoidCallback onFilters;
  final VoidCallback onExport;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xxl,
        vertical: AppSpacing.md,
      ),
      child: Row(
        children: [
          PressScale(
            onTap: () => context.router.maybePop(),
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: AppColors.surface,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.surfaceVariant),
              ),
              child: const Icon(
                LucideIcons.chevronLeft,
                size: 20,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: AppFont.titleMedium.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          PressScale(
            onTap: onExport,
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: AppColors.surface,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.surfaceVariant),
              ),
              child: const Icon(
                LucideIcons.share,
                size: 18,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          PressScale(
            onTap: onFilters,
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: filtersActive ? AppColors.primary : AppColors.surface,
                shape: BoxShape.circle,
                border: Border.all(
                  color: filtersActive
                      ? AppColors.primary
                      : AppColors.surfaceVariant,
                ),
              ),
              child: Icon(
                LucideIcons.slidersHorizontal,
                size: 19,
                color: filtersActive ? Colors.white : AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.hint,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: AppFont.bodyMedium.copyWith(color: AppColors.textPrimary),
        decoration: InputDecoration(
          isDense: true,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: 13,
          ),
          hintText: hint,
          hintStyle: AppFont.bodyMedium.copyWith(color: AppColors.textMuted),
          prefixIcon: const Icon(
            LucideIcons.search,
            size: 18,
            color: AppColors.textMuted,
          ),
          prefixIconConstraints: const BoxConstraints(minWidth: 44),
        ),
      ),
    );
  }
}

/// All / Income / Expense chips.
class _FilterRow extends StatelessWidget {
  const _FilterRow({required this.selected, required this.onChanged});

  final ETransactionType? selected;
  final ValueChanged<ETransactionType?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final options = <(ETransactionType?, String)>[
      (null, l10n.txFilterAll),
      (ETransactionType.income, l10n.dashboardIncome),
      (ETransactionType.expense, l10n.dashboardExpense),
    ];
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: options.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
        itemBuilder: (context, i) {
          final (type, label) = options[i];
          final isSelected = type == selected;
          return PressScale(
            onTap: () => onChanged(type),
            child: AnimatedContainer(
              duration: AppDurations.fast,
              curve: AppCurves.gentle,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isSelected ? AppColors.primary : AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.full),
                border: Border.all(
                  color: isSelected
                      ? AppColors.primary
                      : AppColors.surfaceVariant,
                ),
              ),
              child: Text(
                label,
                style: AppFont.labelMedium.copyWith(
                  color: isSelected ? Colors.white : AppColors.textSecondary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// One transaction row: category icon tile, merchant + category·wallet, and
/// the signed amount coloured by type.
class _TxTile extends StatelessWidget {
  const _TxTile({
    required this.record,
    required this.localeTag,
    required this.onTap,
  });

  final TransactionRecord record;
  final String localeTag;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = record;
    final amountColor = t.isIncome ? AppColors.income : AppColors.textPrimary;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: PressScale(
        onTap: onTap,
        pressedScale: 0.98,
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: AppColors.surfaceVariant),
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: t.category.color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(t.category.icon, color: t.category.color, size: 21),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFont.titleSmall.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${t.category.labelOf(l10n)} · ${t.timeLabel(localeTag)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFont.bodySmall.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Consumer(
                builder: (context, ref, _) => Text(
                  '${t.sign} ${ref.watch(moneyFormatterProvider).format(t.amountKhr)}',
                  style: AppFont.titleSmall.copyWith(
                    color: amountColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The advanced-filter selection returned by [_FiltersSheet].
class _TxFilters {
  const _TxFilters({this.category, this.from, this.to});
  final TxCategory? category;
  final DateTime? from;
  final DateTime? to;
}

/// Bottom sheet: filter by category and/or a date range. Returns the chosen
/// [_TxFilters] on Apply, or an empty one on Clear all.
class _FiltersSheet extends ConsumerStatefulWidget {
  const _FiltersSheet({this.category, this.from, this.to});

  final TxCategory? category;
  final DateTime? from;
  final DateTime? to;

  @override
  ConsumerState<_FiltersSheet> createState() => _FiltersSheetState();
}

class _FiltersSheetState extends ConsumerState<_FiltersSheet> {
  late TxCategory? _category = widget.category;
  late DateTime? _from = widget.from;
  late DateTime? _to = widget.to;

  Future<void> _pickDate({required bool isFrom}) async {
    final initial = (isFrom ? _from : _to) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null || !mounted) return;
    setState(() => isFrom ? _from = picked : _to = picked);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final localeTag = Localizations.localeOf(context).toString();
    final dateFmt = DateFormat.yMMMd(localeTag);
    final userCats = ref.watch(userCategoriesProvider).valueOrNull;
    final categories = <TxCategory>[
      ...expenseCategories,
      ...incomeCategories,
      if (userCats != null) ...userCats.expense,
      if (userCats != null) ...userCats.income,
    ];

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.xxl,
          AppSpacing.lg,
          AppSpacing.xxl,
          AppSpacing.xxl + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.surfaceVariant,
                  borderRadius: BorderRadius.circular(AppRadius.full),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Center(
              child: Text(
                l10n.txFilters,
                style: AppFont.titleMedium.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            _label(l10n.txFilterDateRange),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: _DateField(
                    label: l10n.txFilterFrom,
                    value: _from == null
                        ? l10n.txFilterAny
                        : dateFmt.format(_from!),
                    onTap: () => _pickDate(isFrom: true),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: _DateField(
                    label: l10n.txFilterTo,
                    value: _to == null
                        ? l10n.txFilterAny
                        : dateFmt.format(_to!),
                    onTap: () => _pickDate(isFrom: false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xl),
            _label(l10n.txFilterCategory),
            const SizedBox(height: AppSpacing.sm),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: SingleChildScrollView(
                child: Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    _CategoryChip(
                      label: l10n.txFilterAny,
                      selected: _category == null,
                      onTap: () => setState(() => _category = null),
                    ),
                    for (final c in categories)
                      _CategoryChip(
                        label: c.labelOf(l10n),
                        icon: c.icon,
                        color: c.color,
                        selected: _category?.id == c.id,
                        onTap: () => setState(() => _category = c),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () =>
                        Navigator.of(context).pop(const _TxFilters()),
                    child: Text(l10n.txFilterClearAll),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: PrimaryButton(
                    label: l10n.txFilterApply,
                    onPressed: () => Navigator.of(context).pop(
                      _TxFilters(category: _category, from: _from, to: _to),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(String text) => Text(
    text,
    style: AppFont.labelLarge.copyWith(
      color: AppColors.textSecondary,
      fontWeight: FontWeight.w600,
    ),
  );
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: AppFont.labelSmall.copyWith(color: AppColors.textMuted),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: AppFont.bodyMedium.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.color,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return PressScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.full),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.surfaceVariant,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 15,
                color: selected ? Colors.white : (color ?? AppColors.textMuted),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: AppFont.labelMedium.copyWith(
                color: selected ? Colors.white : AppColors.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                LucideIcons.receiptText,
                size: 32,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              title,
              style: AppFont.titleMedium.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              body,
              textAlign: TextAlign.center,
              style: AppFont.bodyMedium.copyWith(color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
