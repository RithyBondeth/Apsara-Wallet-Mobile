import 'package:apsara_wallet_mobile/core/extensions/buildcontext_extension.dart';
import 'package:apsara_wallet_mobile/core/networks/api_error_l10n.dart';
import 'package:apsara_wallet_mobile/core/themes/app_spacing.dart';
import 'package:apsara_wallet_mobile/features/security/application/app_lock_controller.dart';
import 'package:apsara_wallet_mobile/routes/app_routes.dart';
import 'package:apsara_wallet_mobile/shared/widgets/buttons/social_button.dart';
import 'package:apsara_wallet_mobile/shared/widgets/layout/or_divider.dart';
import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/auth_controller.dart';
import '../../data/auth_models.dart';
import '../../data/auth_repository.dart';
import '../auth_ui_helpers.dart';

class CloudProviderButtons extends ConsumerWidget {
  const CloudProviderButtons({super.key});

  Future<void> _signIn(
    BuildContext context,
    WidgetRef ref,
    SocialProvider provider,
  ) async {
    context.hideKeyboard();
    final ok = await ref
        .read(authControllerProvider.notifier)
        .loginWithProvider(provider);
    if (!context.mounted) return;
    if (ok) {
      ref.read(appLockControllerProvider.notifier).markUnlocked();
      context.router.replaceAll([const DashboardRoute()]);
    } else {
      final error = ref.read(authControllerProvider).errorMessage;
      if (error != null) {
        showAuthSnackBar(context, localizedApiError(context.l10n, error));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final providers =
        ref.watch(enabledSocialProvidersProvider).valueOrNull ?? const [];
    if (providers.isEmpty) return const SizedBox.shrink();
    final submitting = ref.watch(
      authControllerProvider.select((state) => state.isSubmitting),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.xxl),
        const OrDivider(),
        for (final provider in providers) ...[
          const SizedBox(height: AppSpacing.lg),
          SocialButton(
            svg: switch (provider) {
              SocialProvider.google => BrandSvg.google,
              SocialProvider.telegram => BrandSvg.telegram,
            },
            label: switch (provider) {
              SocialProvider.google => context.l10n.authContinueWithGoogle,
              SocialProvider.telegram => context.l10n.authContinueWithTelegram,
            },
            onPressed: submitting
                ? null
                : () => _signIn(context, ref, provider),
          ),
        ],
      ],
    );
  }
}
