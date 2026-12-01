import '../widgets/local_backup_sheet.dart';
import 'package:apsara_wallet_mobile/shared/widgets/navigation/app_bottom_bar.dart';
import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:apsara_wallet_mobile/core/extensions/buildcontext_extension.dart';
import 'package:apsara_wallet_mobile/core/themes/app_colors.dart';
import 'package:apsara_wallet_mobile/core/themes/app_font.dart';
import 'package:apsara_wallet_mobile/core/themes/app_spacing.dart';
import 'package:apsara_wallet_mobile/features/auth/application/auth_controller.dart';
import 'package:apsara_wallet_mobile/features/budget/data/budget_providers.dart';
import 'package:apsara_wallet_mobile/features/profile/data/profile_data.dart';
import 'package:apsara_wallet_mobile/features/profile/presentation/widgets/profile_header.dart';
import 'package:apsara_wallet_mobile/features/transactions/data/transaction_providers.dart';
import 'package:apsara_wallet_mobile/features/wallets/data/wallet_providers.dart';
import 'package:apsara_wallet_mobile/features/profile/presentation/widgets/profile_stats_card.dart';
import 'package:apsara_wallet_mobile/features/profile/presentation/widgets/settings_section.dart';
import 'package:apsara_wallet_mobile/features/profile/presentation/widgets/settings_tile.dart';
import 'package:apsara_wallet_mobile/routes/app_routes.dart';
import 'package:apsara_wallet_mobile/shared/widgets/motion/fade_slide_in.dart';

/// The account hub: emerald hero with avatar & membership, a stats strip, and
/// grouped account / preference / support menus.
@RoutePage()
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen>
    with SingleTickerProviderStateMixin {
  /// One-shot entrance cascade.
  late final AnimationController _intro;

  /// Profile header/stats: identity (name/email/phone) comes from the
  /// Fully real now: identity (name/email/phone) from the signed-in user, the
  /// counts from the live wallet/transaction/budget providers, and the badge
  /// from the account's real creation date. Falls back gracefully while data
  /// is still loading (0 counts, empty badge → badge hidden).
  ProfileData get _data {
    final user = ref.watch(authControllerProvider).user;

    final walletCount = ref.watch(walletsProvider).valueOrNull?.length ?? 0;
    final transactionCount =
        ref.watch(transactionsProvider).valueOrNull?.length ?? 0;
    final budgetCount =
        ref.watch(budgetDataProvider).valueOrNull?.categories.length ?? 0;

    final createdAt = user?.createdAt;
    final membership = createdAt != null
        ? context.l10n.profileMemberSince(createdAt.year)
        : '';

    return ProfileData(
      fullName: user?.displayName ?? '',
      email: user?.isLocal == true
          ? context.l10n.localAccountLabel
          : user?.email ?? '',
      phone: user?.phone ?? '',
      membership: membership,
      memberSince: membership,
      walletCount: walletCount,
      transactionCount: transactionCount,
      budgetCount: budgetCount,
    );
  }

  @override
  void initState() {
    super.initState();
    _intro = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    )..forward();
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  void _openSettings() => context.router.push(const SettingsRoute());

  void _confirmSignOut({bool cloud = false}) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => _SignOutSheet(
        isLocal: ref.read(authControllerProvider).user?.isLocal == true,
        onConfirm: () async {
          Navigator.of(context).pop();
          await ref.read(authControllerProvider.notifier).logout();
          if (!mounted) return;
          this.context.router.replaceAll([
            cloud ? const LoginRoute() : const WelcomeRoute(),
          ]);
        },
      ),
    );
  }

  /// Profile is the fourth tab, so it carries the same dock as the other
  /// three — without it the only way out was the back arrow.
  void _onNavSelect(int index) {
    if (index == 3) return; // already on Profile
    switch (index) {
      case 0:
        // Home is the stack root — unwind to it rather than stacking.
        context.router.popUntilRoot();
      case 1:
        // Sibling tab: swap in place so the stack stays [Dashboard, tab].
        context.router.replace(const AnalyticsRoute());
      case 2:
        context.router.replace(const WalletsRoute());
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomSafe = MediaQuery.of(context).padding.bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.background,
        // Body flows under the floating nav capsule so its blur has content.
        extendBody: true,
        floatingActionButton: AppBottomBarCenterButton(
          onTap: () => context.router.push(AddTransactionRoute()),
        ),
        floatingActionButtonLocation: const AppBottomBarCenterLocation(),
        bottomNavigationBar: AppBottomBar(
          currentIndex: 3,
          onSelect: _onNavSelect,
        ),
        body: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.only(
            bottom: bottomSafe + AppBottomBar.clearance + AppSpacing.xl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // --- Header with floating stats strip ---------------------
              Stack(
                clipBehavior: Clip.none,
                children: [
                  FadeSlideIn(
                    controller: _intro,
                    start: 0.0,
                    end: 0.5,
                    offset: const Offset(0, 14),
                    child: ProfileHeader(
                      data: _data,
                      onBack: () => context.router.maybePop(),
                      onSettings: _openSettings,
                    ),
                  ),
                  Positioned(
                    left: AppSpacing.xxl,
                    right: AppSpacing.xxl,
                    bottom: -40,
                    child: FadeSlideIn(
                      controller: _intro,
                      start: 0.18,
                      end: 0.62,
                      offset: const Offset(0, 24),
                      scaleFrom: 0.94,
                      child: ProfileStatsCard(data: _data),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 40 + AppSpacing.xl),

              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FadeSlideIn(
                      controller: _intro,
                      start: 0.30,
                      end: 0.78,
                      child: SettingsSection(
                        title: context.l10n.profileSectionAccount,
                        children: [
                          if (ref.watch(authControllerProvider).user?.isLocal ==
                              true) ...[
                            SettingsTile(
                              icon: LucideIcons.hardDrive,
                              title: context.l10n.localBackupTitle,
                              subtitle: context.l10n.localAccountNotice,
                              onTap: () => showLocalBackupSheet(context),
                            ),
                            SettingsTile(
                              icon: LucideIcons.cloud,
                              title: context.l10n.localCloudSignIn,
                              onTap: () => _confirmSignOut(cloud: true),
                            ),
                          ],
                          SettingsTile(
                            icon: LucideIcons.user,
                            title: context.l10n.profilePersonalInfo,
                            subtitle: context.l10n.profilePersonalInfoSubtitle,
                            onTap: () =>
                                context.router.push(const EditProfileRoute()),
                          ),
                          SettingsTile(
                            icon: LucideIcons.wallet,
                            title: context.l10n.profileMyWallets,
                            subtitle: context.l10n.profileLinkedAccounts(
                              _data.walletCount,
                            ),
                            iconColor: AppColors.info,
                            onTap: () =>
                                context.router.push(const WalletsRoute()),
                          ),
                          SettingsTile(
                            icon: LucideIcons.shieldCheck,
                            title: context.l10n.profileSecurityPrivacy,
                            subtitle: context.l10n.profileSecuritySubtitle,
                            iconColor: AppColors.income,
                            onTap: () =>
                                context.router.push(const SecurityRoute()),
                          ),
                          SettingsTile(
                            icon: LucideIcons.bell,
                            title: context.l10n.profileNotifications,
                            iconColor: AppColors.warning,
                            onTap: () =>
                                context.router.push(const NotificationsRoute()),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    FadeSlideIn(
                      controller: _intro,
                      start: 0.40,
                      end: 0.86,
                      child: SettingsSection(
                        title: context.l10n.profileSectionPreferences,
                        children: [
                          SettingsTile(
                            icon: LucideIcons.settings,
                            title: context.l10n.profileSettings,
                            subtitle: context.l10n.profileSettingsSubtitle,
                            onTap: _openSettings,
                          ),
                          SettingsTile(
                            icon: LucideIcons.shapes,
                            title: context.l10n.profileCategories,
                            subtitle: context.l10n.profileCategoriesSubtitle,
                            onTap: () =>
                                context.router.push(const CategoriesRoute()),
                          ),
                          SettingsTile(
                            icon: LucideIcons.target,
                            title: context.l10n.profileSavingsGoals,
                            subtitle: context.l10n.profileSavingsGoalsSubtitle,
                            iconColor: AppColors.accent,
                            onTap: () =>
                                context.router.push(const SavingsGoalsRoute()),
                          ),
                          SettingsTile(
                            icon: LucideIcons.repeat,
                            title: context.l10n.profileRecurring,
                            subtitle: context.l10n.profileRecurringSubtitle,
                            onTap: () =>
                                context.router.push(const RecurringRoute()),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    FadeSlideIn(
                      controller: _intro,
                      start: 0.50,
                      end: 0.94,
                      child: SettingsSection(
                        title: context.l10n.profileSectionSupport,
                        children: [
                          SettingsTile(
                            icon: LucideIcons.circleHelp,
                            title: context.l10n.profileHelpSupport,
                            onTap: () =>
                                context.router.push(const HelpSupportRoute()),
                          ),
                          SettingsTile(
                            icon: LucideIcons.info,
                            title: context.l10n.profileAboutApp,
                            iconColor: AppColors.info,
                            onTap: () =>
                                context.router.push(const AboutRoute()),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    FadeSlideIn(
                      controller: _intro,
                      start: 0.58,
                      end: 1.0,
                      child: SettingsSection(
                        children: [
                          SettingsTile(
                            icon: LucideIcons.logOut,
                            title: context.l10n.profileSignOut,
                            destructive: true,
                            showChevron: false,
                            onTap: _confirmSignOut,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Center(
                      child: Text(
                        'Apsara Wallet · v1.0.0',
                        style: AppFont.bodySmall.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Confirmation sheet shown before signing out.
class _SignOutSheet extends StatelessWidget {
  const _SignOutSheet({required this.onConfirm, this.isLocal = false});
  final bool isLocal;

  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final bottomSafe = MediaQuery.of(context).padding.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xxl,
        AppSpacing.lg,
        AppSpacing.xxl,
        bottomSafe + AppSpacing.xxl,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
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
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.expense.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              LucideIcons.logOut,
              color: AppColors.expense,
              size: 26,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            context.l10n.profileSignOutConfirmTitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            isLocal
                ? context.l10n.localSignOutNotice
                : context.l10n.profileSignOutConfirmBody,
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
          ),
          const SizedBox(height: AppSpacing.xl),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    side: BorderSide(
                      color: AppColors.textMuted.withValues(alpha: 0.4),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    foregroundColor: AppColors.textPrimary,
                  ),
                  child: Text(context.l10n.commonCancel),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: ElevatedButton(
                  onPressed: onConfirm,
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    backgroundColor: AppColors.expense,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(context.l10n.profileSignOut),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
