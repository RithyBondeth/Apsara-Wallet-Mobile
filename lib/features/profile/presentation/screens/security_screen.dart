import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:apsara_wallet_mobile/core/constants/app_constant.dart';
import 'package:apsara_wallet_mobile/core/extensions/buildcontext_extension.dart';
import 'package:apsara_wallet_mobile/core/themes/app_colors.dart';
import 'package:apsara_wallet_mobile/core/themes/app_font.dart';
import 'package:apsara_wallet_mobile/core/themes/app_radius.dart';
import 'package:apsara_wallet_mobile/core/themes/app_spacing.dart';
import 'package:apsara_wallet_mobile/features/profile/presentation/widgets/settings_section.dart';
import 'package:apsara_wallet_mobile/features/profile/presentation/widgets/settings_sub_scaffold.dart';
import 'package:apsara_wallet_mobile/features/profile/presentation/widgets/settings_tile.dart';
import 'package:apsara_wallet_mobile/features/auth/application/auth_controller.dart';
import 'package:apsara_wallet_mobile/features/profile/presentation/widgets/settings_toggle.dart';
import 'package:apsara_wallet_mobile/features/security/application/app_lock_controller.dart';
import 'package:apsara_wallet_mobile/routes/app_routes.dart';
import 'package:apsara_wallet_mobile/core/networks/api_error_l10n.dart';

/// Security & Privacy. The authentication rows are now live: the app-lock
/// PIN and biometric unlock are backed by [AppLockController]; the remaining
/// rows (2FA, change password) are still placeholders.
@RoutePage()
class SecurityScreen extends ConsumerStatefulWidget {
  const SecurityScreen({super.key});

  @override
  ConsumerState<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends ConsumerState<SecurityScreen> {
  bool _twoFactor = false;
  bool _hideBalance = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!ref.read(appLockControllerProvider).isLoaded) {
        ref.read(appLockControllerProvider.notifier).load();
      }
    });
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.textPrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        content: Text(
          message,
          style: AppFont.bodyMedium.copyWith(color: Colors.white),
        ),
      ),
    );
  }

  /// Confirms deletion and reauthenticates cloud accounts before removing data.
  Future<void> _confirmDeleteAccount() async {
    final l10n = context.l10n;
    final auth = ref.read(authControllerProvider);
    if (auth.isSubmitting) return;
    final isLocal = auth.user?.isLocal == true;
    final socialProvider = auth.user?.socialProvider;
    if (isLocal || socialProvider != null) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            isLocal ? l10n.localDeleteTitle : l10n.deleteAccountDialogTitle,
          ),
          content: Text(
            isLocal ? l10n.localDeleteBody : l10n.authSocialDeleteBody,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.commonCancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.deleteAccountConfirm),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
      final controller = ref.read(authControllerProvider.notifier);
      final ok = socialProvider == null
          ? await controller.deleteAccount('')
          : await controller.deleteSocialAccount(socialProvider);
      if (!mounted) return;
      if (ok) {
        context.router.replaceAll([const WelcomeRoute()]);
      } else {
        final error = ref.read(authControllerProvider).errorMessage;
        if (isLocal) {
          _toast(l10n.deleteAccountFailed);
        } else if (error != null) {
          _toast(localizedApiError(l10n, error));
        }
      }
      return;
    }
    final passwordController = TextEditingController();

    final deleted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        var obscure = true;
        var submitting = false;
        String? error;
        return StatefulBuilder(
          builder: (context, setLocal) {
            Future<void> submit() async {
              if (passwordController.text.isEmpty) {
                setLocal(() => error = l10n.deleteAccountPasswordHint);
                return;
              }
              setLocal(() {
                submitting = true;
                error = null;
              });
              final ok = await ref
                  .read(authControllerProvider.notifier)
                  .deleteAccount(passwordController.text);
              if (!dialogContext.mounted) return;
              if (ok) {
                Navigator.of(dialogContext).pop(true);
              } else {
                setLocal(() {
                  submitting = false;
                  // A wrong password is the one server reply worth relaying;
                  // anything else reads better as the generic failure line.
                  final raw = ref.read(authControllerProvider).errorMessage;
                  error = raw == null
                      ? l10n.deleteAccountFailed
                      : localizedApiError(l10n, raw);
                });
              }
            }

            return AlertDialog(
              title: Text(l10n.deleteAccountDialogTitle),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.deleteAccountDialogBody),
                    const SizedBox(height: AppSpacing.lg),
                    TextField(
                      controller: passwordController,
                      obscureText: obscure,
                      autofocus: true,
                      enabled: !submitting,
                      onSubmitted: (_) => submit(),
                      decoration: InputDecoration(
                        hintText: l10n.deleteAccountPasswordHint,
                        errorText: error,
                        suffixIcon: IconButton(
                          icon: Icon(
                            obscure ? LucideIcons.eye : LucideIcons.eyeOff,
                            size: 18,
                          ),
                          onPressed: () => setLocal(() => obscure = !obscure),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: submitting
                      ? null
                      : () => Navigator.of(dialogContext).pop(false),
                  child: Text(l10n.commonCancel),
                ),
                TextButton(
                  onPressed: submitting ? null : submit,
                  child: submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          l10n.deleteAccountConfirm,
                          style: const TextStyle(
                            color: AppColors.expense,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ],
            );
          },
        );
      },
    );

    passwordController.dispose();
    if (deleted == true && mounted) {
      // Session is already cleared; leave the guarded area for Welcome.
      context.router.replaceAll([const WelcomeRoute()]);
    }
  }

  Future<void> _onAppLockChanged(bool wantOn) async {
    final notifier = ref.read(appLockControllerProvider.notifier);
    if (wantOn) {
      // Enabling app-lock == setting a PIN.
      await context.router.push(PinSetupRoute());
    } else {
      await notifier.disableLock();
      if (mounted) _toast(context.l10n.securityAppLockOff);
    }
  }

  Future<void> _onBiometricChanged(bool wantOn) async {
    final notifier = ref.read(appLockControllerProvider.notifier);
    final lock = ref.read(appLockControllerProvider);
    if (wantOn) {
      if (!lock.isPinSet) {
        _toast(context.l10n.securityNeedPinFirst);
        return;
      }
      if (!lock.isBiometricAvailable) {
        _toast(context.l10n.securityBiometricUnavailable);
        return;
      }
      final ok = await notifier.enableBiometric(
        context.l10n.securityEnableBiometricReason,
      );
      if (!ok && mounted) _toast(context.l10n.securityBiometricUnavailable);
    } else {
      await notifier.disableBiometric();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final lock = ref.watch(appLockControllerProvider);
    final user = ref.watch(authControllerProvider).user;
    return SettingsSubScaffold(
      title: l10n.securityTitle,
      children: [
        SettingsSection(
          title: l10n.securitySectionAuth,
          children: [
            SettingsTile(
              icon: LucideIcons.lockKeyhole,
              title: l10n.securityChangePin,
              subtitle: l10n.securityChangePinSubtitle,
              onTap: () => context.router.push(PinSetupRoute()),
            ),
            SettingsTile(
              icon: LucideIcons.fingerprint,
              title: l10n.securityBiometric,
              subtitle: l10n.securityBiometricSubtitle,
              iconColor: AppColors.income,
              showChevron: false,
              trailing: SettingsToggle(
                value: lock.isBiometricEnabled,
                onChanged: _onBiometricChanged,
              ),
            ),
            if (AppConstants.enableAccountSecurityExtras)
              SettingsTile(
                icon: LucideIcons.shieldCheck,
                title: l10n.securityTwoFactor,
                subtitle: l10n.securityTwoFactorSubtitle,
                iconColor: AppColors.info,
                showChevron: false,
                trailing: SettingsToggle(
                  value: _twoFactor,
                  onChanged: (v) => setState(() => _twoFactor = v),
                ),
              ),
          ],
        ),
        SettingsSection(
          title: l10n.securitySectionPrivacy,
          children: [
            if (user?.isLocal != true && user?.socialProvider == null)
              SettingsTile(
                icon: LucideIcons.keyRound,
                title: l10n.securityChangePassword,
                subtitle: l10n.securityChangePasswordSubtitle,
                onTap: () => context.router.push(const ChangePasswordRoute()),
              ),
            SettingsTile(
              icon: LucideIcons.smartphone,
              title: l10n.securityAppLock,
              subtitle: l10n.securityAppLockSubtitle,
              iconColor: AppColors.warning,
              showChevron: false,
              trailing: SettingsToggle(
                value: lock.isPinSet,
                onChanged: _onAppLockChanged,
              ),
            ),
            SettingsTile(
              icon: LucideIcons.eyeOff,
              title: l10n.securityHideBalance,
              subtitle: l10n.securityHideBalanceSubtitle,
              iconColor: AppColors.textSecondary,
              showChevron: false,
              trailing: SettingsToggle(
                value: _hideBalance,
                onChanged: (v) => setState(() => _hideBalance = v),
              ),
            ),
          ],
        ),
        SettingsSection(
          children: [
            SettingsTile(
              icon: LucideIcons.trash2,
              title: ref.watch(authControllerProvider).user?.isLocal == true
                  ? l10n.localDeleteTitle
                  : l10n.securityDeleteAccount,
              subtitle: ref.watch(authControllerProvider).user?.isLocal == true
                  ? l10n.localDeleteBody
                  : l10n.securityDeleteAccountSubtitle,
              destructive: true,
              showChevron: false,
              onTap: _confirmDeleteAccount,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
      ],
    );
  }
}
