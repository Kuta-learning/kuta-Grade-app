import 'package:dotlottie_loader/dotlottie_loader.dart';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import '../constants/app_colors.dart';
import '../constants/asset_constants.dart';

/// Reusable loading widget that renders a `.lottie` (dotLottie) animation
/// tinted with the app's primary orange accent by default.
///
/// Change [defaultSize], [defaultAssetPath], or [defaultColor] here to update
/// every screen-level loading animation across the app in one place.
class DotLottieLoadingWidget extends StatelessWidget {
  static const String defaultAssetPath = AssetConstants.loadingAnimation1;
  static const double defaultSize = 170;
  static const Color defaultColor = AppColors.orange500;

  final String assetPath;
  final double size;
  final String? label;
  final TextStyle? labelStyle;
  final Color? color;
  final BlendMode blendMode;

  const DotLottieLoadingWidget({
    super.key,
    this.assetPath = defaultAssetPath,
    this.size = defaultSize,
    this.label,
    this.labelStyle,
    this.color = defaultColor,
    this.blendMode = BlendMode.srcIn,
  });

  Widget _buildSpinner() {
    return Center(
      child: SizedBox(
        width: 28,
        height: 28,
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          color: color ?? AppColors.orange500,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isTesting = WidgetsBinding.instance.runtimeType.toString().contains(
      'Test',
    );

    Widget animation;
    if (isTesting) {
      animation = _buildSpinner();
    } else {
      animation = DotLottieLoader.fromAsset(
        assetPath,
        frameBuilder: (context, dotlottie) {
          Widget child;
          if (dotlottie == null || dotlottie.animations.isEmpty) {
            child = KeyedSubtree(
              key: ValueKey('fallback_$assetPath'),
              child: _buildSpinner(),
            );
          } else {
            Widget lottie = Lottie.memory(
              dotlottie.animations.values.first,
              width: size,
              height: size,
              fit: BoxFit.contain,
              repeat: true,
            );

            if (color != null) {
              lottie = ColorFiltered(
                colorFilter: ColorFilter.mode(color!, blendMode),
                child: lottie,
              );
            }

            child = KeyedSubtree(
              key: ValueKey('lottie_$assetPath'),
              child: lottie,
            );
          }

          // Smoothly cross-fade from the fallback spinner into the animation.
          return AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            child: child,
          );
        },
        errorBuilder: (context, error, stackTrace) => _buildSpinner(),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(width: size, height: size, child: animation),
        if (label != null) ...[
          const SizedBox(height: 12),
          Text(
            label!,
            style:
                labelStyle ??
                theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  letterSpacing: 0.3,
                ),
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }
}
