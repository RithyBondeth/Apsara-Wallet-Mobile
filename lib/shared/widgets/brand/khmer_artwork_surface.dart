import 'package:flutter/material.dart';

import 'package:apsara_wallet_mobile/core/constants/asset_path_constant.dart';
import 'package:apsara_wallet_mobile/core/themes/app_gradients.dart';
import 'package:apsara_wallet_mobile/core/themes/app_radius.dart';

enum KhmerArtwork {
  angkorSunset(AssetPathConstant.angkorSunset, Alignment(0.85, -0.15)),
  lotusRelief(AssetPathConstant.khmerLotusRelief, Alignment(0.7, 0.15)),
  holSilk(AssetPathConstant.khmerHolSilk, Alignment.centerRight);

  const KhmerArtwork(this.asset, this.alignment);

  final String asset;
  final Alignment alignment;
}

/// Decorative artwork fills the surface while the content determines its size.
class KhmerArtworkSurface extends StatelessWidget {
  const KhmerArtworkSurface({
    super.key,
    required this.artwork,
    required this.borderRadius,
    this.padding = EdgeInsets.zero,
    required this.child,
  });

  static const headerRadius = BorderRadius.vertical(
    bottom: Radius.circular(AppRadius.xxl),
  );

  static const backgroundColor = AppGradients.emeraldDeep;

  static final _artworkTint = _luminanceTint(
    backgroundColor,
    AppGradients.goldLight,
  );

  static final _contentScrim = LinearGradient(
    stops: const [0, 0.54, 1],
    colors: [
      backgroundColor.withValues(alpha: 0.88),
      backgroundColor.withValues(alpha: 0.66),
      backgroundColor.withValues(alpha: 0.30),
    ],
  );

  static final _topScrim = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: const [0, 0.48],
    colors: [
      backgroundColor.withValues(alpha: 0.68),
      backgroundColor.withValues(alpha: 0),
    ],
  );

  /// Maps the image's luminance onto the brand colors while preserving detail.
  static ColorFilter _luminanceTint(Color shadow, Color highlight) {
    const luminanceWeights = [0.2126, 0.7152, 0.0722];
    final shadowChannels = [shadow.r, shadow.g, shadow.b];
    final highlightChannels = [highlight.r, highlight.g, highlight.b];

    return ColorFilter.matrix([
      for (var channel = 0; channel < 3; channel++) ...[
        for (final weight in luminanceWeights)
          (highlightChannels[channel] - shadowChannels[channel]) * weight,
        0,
        shadowChannels[channel] * 255,
      ],
      // Keep the image alpha channel intact.
      0, 0, 0, 1, 0,
    ]);
  }

  final KhmerArtwork artwork;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: [
          BoxShadow(
            color: backgroundColor.withValues(alpha: 0.22),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: backgroundColor,
                  image: DecorationImage(
                    image: AssetImage(artwork.asset),
                    colorFilter: _artworkTint,
                    fit: BoxFit.cover,
                    alignment: artwork.alignment,
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: _contentScrim),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: _topScrim),
              ),
            ),
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
  }
}
