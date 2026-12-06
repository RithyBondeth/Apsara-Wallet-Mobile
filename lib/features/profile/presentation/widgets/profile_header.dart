import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:apsara_wallet_mobile/core/extensions/buildcontext_extension.dart';
import 'package:apsara_wallet_mobile/core/themes/app_font.dart';
import 'package:apsara_wallet_mobile/core/themes/app_gradients.dart';
import 'package:apsara_wallet_mobile/core/themes/app_spacing.dart';
import 'package:apsara_wallet_mobile/shared/widgets/brand/khmer_artwork_surface.dart';
import 'package:apsara_wallet_mobile/features/profile/data/profile_data.dart';

/// Compact account identity over the Khmer lotus artwork.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({
    super.key,
    required this.data,
    required this.accountLabel,
    required this.onBack,
    required this.onSettings,
  });

  final ProfileData data;
  final String accountLabel;
  final VoidCallback onBack;
  final VoidCallback onSettings;

  static const Color _ivory = Color(0xFFF3F1E7);

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;

    return KhmerArtworkSurface(
      artwork: KhmerArtwork.lotusRelief,
      borderRadius: KhmerArtworkSurface.headerRadius,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.xxl,
          topInset + AppSpacing.sm,
          AppSpacing.xxl,
          AppSpacing.lg,
        ),
        child: Column(
          children: [
            _topBar(context),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                _Avatar(initials: data.initials),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (data.fullName.isNotEmpty)
                        Text(
                          data.fullName,
                          style: AppFont.titleLarge.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      if (data.email.isNotEmpty)
                        Text(
                          data.email,
                          style: AppFont.bodySmall.copyWith(color: _ivory),
                        ),
                      if (accountLabel.isNotEmpty || data.membership.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.xs),
                          child: Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.xs,
                            children: [
                              if (accountLabel.isNotEmpty)
                                Text(
                                  accountLabel,
                                  style: AppFont.labelMedium.copyWith(
                                    color: AppGradients.goldLight,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              if (data.membership.isNotEmpty)
                                Text(
                                  data.membership,
                                  style: AppFont.labelMedium.copyWith(
                                    color: _ivory,
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _topBar(BuildContext context) {
    return Row(
      children: [
        _CircleIconButton(
          icon: LucideIcons.arrowLeft,
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          onTap: onBack,
        ),
        Expanded(
          child: Text(
            context.l10n.profileTitle,
            textAlign: TextAlign.center,
            style: AppFont.titleMedium.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        _CircleIconButton(
          icon: LucideIcons.settings,
          tooltip: context.l10n.profileSettings,
          onTap: onSettings,
        ),
      ],
    );
  }
}

/// Gold-ringed circular avatar showing the user's initials.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.initials});

  final String initials;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 52,
      height: 52,
      padding: const EdgeInsets.all(2),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: AppGradients.goldFoil,
        boxShadow: [
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 16,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Container(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppGradients.emeraldGlow, AppGradients.emeraldDeep],
          ),
        ),
        alignment: Alignment.center,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            initials,
            style: AppFont.titleMedium.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

/// Translucent circular icon button used in the header's top bar.
class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      icon: Icon(icon, size: 19),
      style: IconButton.styleFrom(
        backgroundColor: Colors.white.withValues(alpha: 0.14),
        foregroundColor: Colors.white,
        side: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
      ),
    );
  }
}
