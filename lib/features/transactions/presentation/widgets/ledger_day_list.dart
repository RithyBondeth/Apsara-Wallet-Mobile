import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:apsara_wallet_mobile/core/extensions/buildcontext_extension.dart';
import 'package:apsara_wallet_mobile/core/providers/money_format_provider.dart';
import 'package:apsara_wallet_mobile/core/themes/app_colors.dart';
import 'package:apsara_wallet_mobile/core/themes/app_font.dart';
import 'package:apsara_wallet_mobile/core/themes/app_radius.dart';
import 'package:apsara_wallet_mobile/core/themes/app_spacing.dart';
import 'package:apsara_wallet_mobile/features/transactions/data/transaction_record.dart';

/// Lays out newest-first activity as continuous groups while building rows lazily.
class LedgerDayList extends StatelessWidget {
  const LedgerDayList({
    super.key,
    required this.dates,
    required this.now,
    required this.itemBuilder,
  });

  final List<DateTime> dates;
  final DateTime now;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toString();
    const corner = Radius.circular(AppRadius.lg);

    return SliverList.builder(
      itemCount: dates.length,
      itemBuilder: (context, i) {
        final date = dates[i];
        final first = i == 0 || !DateUtils.isSameDay(dates[i - 1], date);
        final last =
            i == dates.length - 1 || !DateUtils.isSameDay(date, dates[i + 1]);
        final surface = Material(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(
            top: first ? corner : Radius.zero,
            bottom: last ? corner : Radius.zero,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              itemBuilder(context, i),
              if (!last)
                const Divider(
                  height: 1,
                  thickness: 1,
                  indent: AppSpacing.xxl,
                  endIndent: AppSpacing.md,
                  color: AppColors.surfaceVariant,
                ),
            ],
          ),
        );
        if (!first) return surface;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.only(
                top: i == 0 ? AppSpacing.xs : AppSpacing.lg,
                bottom: AppSpacing.sm,
                left: AppSpacing.xs,
              ),
              child: Semantics(
                header: true,
                child: Text(
                  transactionGroupLabel(context.l10n, locale, date, now),
                  style: AppFont.labelMedium.copyWith(
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            surface,
          ],
        );
      },
    );
  }
}

class LedgerEntryTile extends ConsumerWidget {
  const LedgerEntryTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.tint,
    required this.amountKhr,
    required this.incoming,
    this.onTap,
  });

  factory LedgerEntryTile.transaction(
    BuildContext context,
    TransactionRecord record, {
    required VoidCallback onTap,
  }) {
    final locale = Localizations.localeOf(context).toString();
    return LedgerEntryTile(
      title: record.title,
      subtitle:
          '${record.category.labelOf(context.l10n)} · ${record.timeLabel(locale)}',
      icon: record.category.icon,
      tint: record.category.color,
      amountKhr: record.amountKhr,
      incoming: record.isIncome,
      onTap: onTap,
    );
  }

  final String title;
  final String subtitle;
  final IconData icon;
  final Color tint;
  final int amountKhr;
  final bool incoming;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final money = ref.watch(moneyFormatterProvider);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(icon, color: tint, size: 20),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              flex: 4,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppFont.titleSmall.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    subtitle,
                    style: AppFont.bodySmall.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Flexible(
              flex: 3,
              child: SizedBox(
                width: double.infinity,
                child: Text(
                  '${incoming ? '+' : '-'} ${money.format(amountKhr)}',
                  textAlign: TextAlign.end,
                  style: AppFont.titleSmall.copyWith(
                    color: incoming ? AppColors.income : AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
