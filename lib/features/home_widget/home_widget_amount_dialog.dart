import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:apsara_wallet_mobile/core/extensions/buildcontext_extension.dart';
import 'package:apsara_wallet_mobile/core/themes/app_spacing.dart';
import 'package:apsara_wallet_mobile/features/home_widget/home_widget_display.dart';
import 'package:apsara_wallet_mobile/features/wallets/data/wallet_models.dart';
import 'package:apsara_wallet_mobile/features/wallets/data/wallet_providers.dart';

class HomeWidgetAmountDialog extends ConsumerStatefulWidget {
  const HomeWidgetAmountDialog({required this.initial, super.key});

  final HomeWidgetDisplay initial;

  @override
  ConsumerState<HomeWidgetAmountDialog> createState() =>
      _HomeWidgetAmountDialogState();
}

class _HomeWidgetAmountDialogState
    extends ConsumerState<HomeWidgetAmountDialog> {
  late HomeWidgetMetric _metric = widget.initial.metric;
  late String? _walletId = widget.initial.walletId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final choosingWallet = _metric == HomeWidgetMetric.wallet;
    final wallets = choosingWallet ? ref.watch(walletsProvider) : null;
    final available = wallets?.valueOrNull
        ?.where((wallet) => wallet.id != null)
        .toList();
    final selectedId =
        available?.any((wallet) => wallet.id == _walletId) == true
        ? _walletId
        : null;

    return AlertDialog(
      title: Text(l10n.settingsWidgetAmount),
      scrollable: true,
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.settingsWidgetAmountHint),
            const SizedBox(height: AppSpacing.sm),
            RadioGroup<HomeWidgetMetric>(
              groupValue: _metric,
              onChanged: (metric) {
                if (metric != null) setState(() => _metric = metric);
              },
              child: Column(
                children: [
                  for (final metric in HomeWidgetMetric.values)
                    RadioListTile<HomeWidgetMetric>(
                      contentPadding: EdgeInsets.zero,
                      title: Text(metric.label(l10n)),
                      value: metric,
                    ),
                ],
              ),
            ),
            if (choosingWallet)
              _walletPicker(available, selectedId, loading: wallets!.isLoading),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: choosingWallet && selectedId == null
              ? null
              : () => Navigator.pop(context, (
                  metric: _metric,
                  walletId: selectedId,
                )),
          child: Text(l10n.commonSave),
        ),
      ],
    );
  }

  Widget _walletPicker(
    List<Wallet>? wallets,
    String? selectedId, {
    required bool loading,
  }) {
    final l10n = context.l10n;
    if (wallets == null) {
      if (loading) return const LinearProgressIndicator();
      return Text(l10n.settingsWidgetWalletsUnavailable);
    }
    if (wallets.isEmpty) return Text(l10n.settingsWidgetNoWallets);
    return DropdownButton<String>(
      isExpanded: true,
      value: selectedId,
      hint: Text(l10n.settingsWidgetChooseWallet),
      items: [
        for (final wallet in wallets)
          DropdownMenuItem(
            value: wallet.id,
            child: Text(wallet.name, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (id) => setState(() => _walletId = id),
    );
  }
}
