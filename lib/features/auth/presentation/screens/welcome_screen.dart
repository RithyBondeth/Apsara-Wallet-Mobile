import '../../../profile/presentation/widgets/local_backup_sheet.dart';
import '../../../auth/application/auth_controller.dart';
import '../../../security/application/app_lock_controller.dart';
import 'dart:math' as math;

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:apsara_wallet_mobile/core/constants/app_constant.dart';
import 'package:apsara_wallet_mobile/core/constants/asset_path_constant.dart';
import 'package:apsara_wallet_mobile/core/extensions/buildcontext_extension.dart';
import 'package:apsara_wallet_mobile/core/themes/app_colors.dart';
import 'package:apsara_wallet_mobile/core/themes/app_font.dart';
import 'package:apsara_wallet_mobile/core/themes/app_gradients.dart';
import 'package:apsara_wallet_mobile/core/themes/app_spacing.dart';
import 'package:apsara_wallet_mobile/routes/app_routes.dart';
import 'package:apsara_wallet_mobile/shared/widgets/brand/aurora_background.dart';
import 'package:apsara_wallet_mobile/shared/widgets/buttons/primary_button.dart';
import 'package:apsara_wallet_mobile/shared/widgets/buttons/secondary_button.dart';
import 'package:apsara_wallet_mobile/shared/widgets/controls/language_switcher.dart';
import 'package:apsara_wallet_mobile/shared/widgets/motion/fade_slide_in.dart';

/// Entry point for on-device wallets and cloud accounts.
@RoutePage()
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen>
    with TickerProviderStateMixin {
  /// One-shot entrance cascade.
  late final AnimationController _intro;

  /// Endless ambient loop: aurora drift + floating apsara.
  late final AnimationController _ambient;

  @override
  void initState() {
    super.initState();
    _intro = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..forward();
    _ambient = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 9000),
    )..repeat();
  }

  @override
  void dispose() {
    _intro.dispose();
    _ambient.dispose();
    super.dispose();
  }

  Future<void> _useDevice() async {
    final ok = await ref
        .read(authControllerProvider.notifier)
        .useOnThisDevice(name: context.l10n.localDefaultName);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.localOpenFailed)));
      return;
    }
    final lock = ref.read(appLockControllerProvider.notifier);
    await lock.load();
    lock.lockIfEnabled();
    if (mounted) context.router.replaceAll([const DashboardRoute()]);
  }

  @override
  Widget build(BuildContext context) {
    final submitting = ref.watch(
      authControllerProvider.select((state) => state.isSubmitting),
    );
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          // --- Misty temple backdrop + living aurora ----------------------
          const Image(
            image: AssetImage(AssetPathConstant.authBackground),
            fit: BoxFit.cover,
          ),
          AnimatedBuilder(
            animation: _ambient,
            builder: (context, _) => AuroraBackground(t: _ambient.value),
          ),

          SafeArea(
            // Scroll-safe: Spacers breathe on tall screens, content scrolls
            // instead of overflowing on short ones.
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: AppSpacing.md),

                        // --- Language chip ------------------------------------
                        FadeSlideIn(
                          controller: _intro,
                          start: 0.6,
                          end: 0.9,
                          offset: const Offset(0, -10),
                          child: const Align(
                            alignment: Alignment.centerRight,
                            child: LanguageSwitcher(),
                          ),
                        ),

                        const Spacer(flex: 2),

                        // --- Floating apsara hero ------------------------------
                        FadeSlideIn(
                          controller: _intro,
                          start: 0.0,
                          end: 0.5,
                          offset: const Offset(0, 24),
                          scaleFrom: 0.88,
                          child: AnimatedBuilder(
                            animation: _ambient,
                            builder: (context, child) {
                              final phase = _ambient.value * 2 * math.pi;
                              return Transform.translate(
                                offset: Offset(
                                  2.5 * math.sin(phase),
                                  6 * math.sin(phase * 2),
                                ),
                                child: child,
                              );
                            },
                            child: _ApsaraHero(ambient: _ambient),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xxl),

                        // --- Welcome wordmark ----------------------------------
                        FadeSlideIn(
                          controller: _intro,
                          start: 0.15,
                          end: 0.55,
                          child: Column(
                            children: [
                              Text(
                                context.l10n.welcomeGreeting,
                                textAlign: TextAlign.center,
                                style: AppFont.headingMedium.copyWith(
                                  color: context.colors.onSurface,
                                ),
                              ),
                              Text(
                                AppConstants.appName,
                                textAlign: TextAlign.center,
                                style: AppFont.headingLarge.copyWith(
                                  color: AppColors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),

                        FadeSlideIn(
                          controller: _intro,
                          start: 0.25,
                          end: 0.62,
                          child: Text(
                            context.l10n.welcomeTagline,
                            textAlign: TextAlign.center,
                            style: AppFont.bodyLarge.copyWith(
                              color: context.colors.onSurfaceVariant,
                              height: 1.5,
                            ),
                          ),
                        ),

                        const Spacer(flex: 3),

                        // --- Actions -------------------------------------------
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            context.l10n.localWelcomeNotice,
                            textAlign: TextAlign.center,
                            style: AppFont.bodySmall,
                          ),
                        ),
                        FadeSlideIn(
                          controller: _intro,
                          start: 0.4,
                          end: 0.78,
                          child: PrimaryButton(
                            label: context.l10n.localUseDevice,
                            loading: submitting,
                            onPressed: submitting ? null : _useDevice,
                          ),
                        ),
                        TextButton(
                          onPressed: submitting
                              ? null
                              : () => showLocalBackupSheet(
                                  context,
                                  restoreOnly: true,
                                ),
                          child: Text(
                            context.l10n.localRestore,
                            style: AppFont.bodySmall.copyWith(
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        FadeSlideIn(
                          controller: _intro,
                          start: 0.5,
                          end: 0.86,
                          child: SecondaryButton(
                            label: context.l10n.localCloudSignIn,
                            onPressed: submitting
                                ? null
                                : () => context.router.push(const LoginRoute()),
                          ),
                        ),
                        TextButton(
                          onPressed: submitting
                              ? null
                              : () => context.router.push(
                                  const OnBoardingRoute(),
                                ),
                          child: Text(
                            context.l10n.welcomeTourLink,
                            style: AppFont.bodySmall.copyWith(
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xxl),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The brand logo over a soft breathing gold halo.
class _ApsaraHero extends StatelessWidget {
  const _ApsaraHero({required this.ambient});

  final AnimationController ambient;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 250,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: ambient,
            builder: (context, _) {
              final pulse =
                  0.75 + 0.25 * math.sin(ambient.value * 2 * math.pi * 3);
              return Container(
                width: 250,
                height: 250,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppGradients.goldLight.withValues(alpha: 0.30 * pulse),
                      AppGradients.goldLight.withValues(alpha: 0),
                    ],
                  ),
                ),
              );
            },
          ),
          Image.asset(AssetPathConstant.logo, height: 230, fit: BoxFit.contain),
        ],
      ),
    );
  }
}
