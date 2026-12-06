import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:apsara_wallet_mobile/core/extensions/buildcontext_extension.dart';
import 'package:apsara_wallet_mobile/core/providers/money_format_provider.dart';
import 'package:apsara_wallet_mobile/core/themes/app_colors.dart';
import 'package:apsara_wallet_mobile/core/themes/app_font.dart';
import 'package:apsara_wallet_mobile/core/themes/app_gradients.dart';
import 'package:apsara_wallet_mobile/core/themes/app_radius.dart';
import 'package:apsara_wallet_mobile/core/themes/app_spacing.dart';
import 'package:apsara_wallet_mobile/features/dashboard/data/dashboard_data.dart';

/// "This Month Overview" summary card — income vs expense totals and an
/// animated budget-usage bar.
class MonthOverviewCard extends ConsumerWidget {
  const MonthOverviewCard({
    super.key,
    required this.data,
    required this.progress,
  });

  final DashboardData data;

  /// 0..1 fill for the budget bar, tweened by the entrance controller.
  final double progress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final money = ref.watch(moneyFormatterProvider);
    final over = data.budgetRemainingKhr < 0;
    final amount = money.format(data.budgetRemainingKhr.abs());
    final headline = data.hasBudget
        ? (over ? l10n.budgetOverAmount(amount) : l10n.budgetLeftAmount(amount))
        : l10n.dashboardNetCashFlow(money.format(data.netCashFlowKhr));

    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: const [
          BoxShadow(
            color: Color(0x12000000),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${l10n.dashboardMonthOverviewTitle} · ${data.monthLabel}',
            style: AppFont.bodySmall.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            headline,
            style: AppFont.titleMedium.copyWith(
              color: (data.hasBudget ? over : data.netCashFlowKhr < 0)
                  ? AppColors.expense
                  : AppColors.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (data.hasBudget) ...[
            const SizedBox(height: AppSpacing.md),
            _BudgetBar(progress: progress, over: over),
          ],
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: _Metric(
                  label: context.l10n.dashboardIncome,
                  amountKhr: data.monthIncomeKhr,
                  color: AppColors.income,
                ),
              ),
              Expanded(
                child: _Metric(
                  label: context.l10n.dashboardExpense,
                  amountKhr: data.monthExpenseKhr,
                  color: AppColors.expense,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.amountKhr,
    required this.color,
  });

  final String label;
  final int amountKhr;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppFont.bodySmall.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.xs),
        Consumer(
          builder: (context, ref, _) => Text(
            ref.watch(moneyFormatterProvider).format(amountKhr),
            style: AppFont.titleMedium.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

/// Rounded track with a gold-to-emerald gradient fill.
class _BudgetBar extends StatelessWidget {
  const _BudgetBar({required this.progress, required this.over});

  final double progress;
  final bool over;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.full),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return Stack(
            children: [
              Container(
                height: 10,
                width: double.infinity,
                color: AppColors.surfaceVariant,
              ),
              Container(
                height: 10,
                width: constraints.maxWidth * progress.clamp(0.0, 1.0),
                decoration: BoxDecoration(
                  color: over ? AppColors.expense : null,
                  gradient: over
                      ? null
                      : const LinearGradient(
                          colors: [AppGradients.emeraldGlow, AppColors.primary],
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
