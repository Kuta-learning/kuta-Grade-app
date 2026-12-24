import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Design system typography tokens extracted from the typography scale specifications.
///
/// Fonts are bundled locally (see `pubspec.yaml`), so no text style in this
/// layer fetches fonts from the network. Supported families:
/// - Poppins (Titles & Headings)
/// - Open Sans (Body, Labels, Captions & UI text)
class AppTypography {
  // Prevent instantiation
  AppTypography._();

  // ==========================================
  // FONT FAMILIES
  // ==========================================
  static const String fontFamilyPoppins = 'Poppins';
  static const String fontFamilyOpenSans = 'Open Sans';

  // ==========================================
  // 1. MOBILE TYPE SCALE (Primary / Mobile App)
  // ==========================================

  /// display-lg (Mobile: 28px / 36px line height, Bold 700)
  static const TextStyle displayLg = TextStyle(
    fontFamily: fontFamilyPoppins,
    fontSize: 28,
    height: 36 / 28,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  /// headline-md (Mobile: 20px / 28px line height, Medium 500) - Auth/Modal Headings
  static const TextStyle headlineMd = TextStyle(
    fontFamily: fontFamilyPoppins,
    fontSize: 20,
    height: 28 / 22,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimary,
  );

  /// headline-lg (Mobile: 22px / 28px line height, Bold 700)
  static const TextStyle headlineLg = TextStyle(
    fontFamily: fontFamilyPoppins,
    fontSize: 22,
    height: 28 / 20,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  /// body-xl (Mobile: 16px / 24px line height, Regular 400) - Subtitles & form inputs
  static const TextStyle bodyXl = TextStyle(
    fontFamily: fontFamilyOpenSans,
    fontSize: 16,
    height: 24 / 16,
    fontWeight: FontWeight.w400,
    color: AppColors.textPrimary,
  );

  /// title-md (Mobile: 16px / 22px line height, SemiBold 600)
  static const TextStyle titleMd = TextStyle(
    fontFamily: fontFamilyPoppins,
    fontSize: 16,
    height: 22 / 16,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  /// body-lg (Mobile: 15px / 22px line height, Regular 400)
  static const TextStyle bodyLg = TextStyle(
    fontFamily: fontFamilyOpenSans,
    fontSize: 15,
    height: 22 / 15,
    fontWeight: FontWeight.w400,
    color: AppColors.textPrimary,
  );

  /// subtitle-lg (Mobile: 18px / 28px line height, Regular 400) - Profile subtitles
  static const TextStyle subtitleLg = TextStyle(
    fontFamily: fontFamilyOpenSans,
    fontSize: 18,
    height: 28 / 18,
    fontWeight: FontWeight.w400,
    color: AppColors.textPrimary,
  );

  /// stat-value (Mobile: 32px / 40px line height, SemiBold 600) - Profile metric values
  static const TextStyle statValue = TextStyle(
    fontFamily: fontFamilyOpenSans,
    fontSize: 32,
    height: 40 / 32,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  /// label-md (Mobile: 14px / 20px line height, SemiBold 600) - Form labels & buttons
  static const TextStyle labelMd = TextStyle(
    fontFamily: fontFamilyOpenSans,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.1,
    color: AppColors.textPrimary,
  );

  /// body-md (Mobile: 14px / 20px line height, Regular 400)
  static const TextStyle bodyMd = TextStyle(
    fontFamily: fontFamilyOpenSans,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w400,
    color: AppColors.textPrimary,
  );

  /// body-md medium (Mobile: 14px / 20px line height, Medium 500)
  static const TextStyle bodyMdMedium = TextStyle(
    fontFamily: fontFamilyOpenSans,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimary,
  );

  /// label-md medium (Mobile: 12px / 16px line height, Medium 500) - Auth hints & dividers
  static const TextStyle labelMdMedium = TextStyle(
    fontFamily: fontFamilyOpenSans,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );

  /// label-md semibold (Mobile: 12px / 16px line height, SemiBold 600) - Link buttons
  static const TextStyle labelMdSemiBold = TextStyle(
    fontFamily: fontFamilyOpenSans,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w600,
    color: AppColors.brandBlue,
  );

  /// label-sm (Mobile: 11px / 14px line height, SemiBold 600)
  static const TextStyle labelSm = TextStyle(
    fontFamily: fontFamilyOpenSans,
    fontSize: 11,
    height: 14 / 11,
    fontWeight: FontWeight.w600,
    color: AppColors.textSecondary,
  );

  /// caption-sm (Mobile: 10px / 15px line height, Regular 400) - Helper text
  static const TextStyle captionSm = TextStyle(
    fontFamily: fontFamilyOpenSans,
    fontSize: 10,
    height: 15 / 10,
    fontWeight: FontWeight.w400,
    color: AppColors.authBrown,
  );

  /// caption-bold (Mobile: 10px / 15px line height, Bold 700) - Badges & security marks
  static const TextStyle captionBold = TextStyle(
    fontFamily: fontFamilyOpenSans,
    fontSize: 10,
    height: 15 / 10,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.0,
    color: AppColors.textSecondary,
  );

  // ==========================================
  // 2. DESKTOP TYPE SCALE
  // ==========================================

  /// display-lg (Desktop: 36px / 44px line height, Bold 700)
  static const TextStyle displayLgDesktop = TextStyle(
    fontFamily: fontFamilyPoppins,
    fontSize: 36,
    height: 44 / 36,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  /// headline-lg (Desktop: 24px / 32px line height, Bold 700)
  static const TextStyle headlineLgDesktop = TextStyle(
    fontFamily: fontFamilyPoppins,
    fontSize: 24,
    height: 32 / 24,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  /// title-md (Desktop: 18px / 24px line height, SemiBold 600)
  static const TextStyle titleMdDesktop = TextStyle(
    fontFamily: fontFamilyPoppins,
    fontSize: 18,
    height: 24 / 18,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  /// body-lg (Desktop: 16px / 24px line height, Regular 400)
  static const TextStyle bodyLgDesktop = TextStyle(
    fontFamily: fontFamilyOpenSans,
    fontSize: 16,
    height: 24 / 16,
    fontWeight: FontWeight.w400,
    color: AppColors.textPrimary,
  );

  /// body-md (Desktop: 14px / 20px line height, Regular 400)
  static const TextStyle bodyMdDesktop = TextStyle(
    fontFamily: fontFamilyOpenSans,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w400,
    color: AppColors.textPrimary,
  );

  /// label-sm (Desktop: 12px / 16px line height, SemiBold 600)
  static const TextStyle labelSmDesktop = TextStyle(
    fontFamily: fontFamilyOpenSans,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w600,
    color: AppColors.textSecondary,
  );

  // ==========================================
  // 3. BACKWARD COMPATIBILITY ALIASES
  // ==========================================
  static const TextStyle heading1 = displayLg;
  static const TextStyle heading2 = headlineLg;
  static const TextStyle body = bodyMd;
  static const TextStyle caption = labelSm;

  // ==========================================
  // 4. RESPONSIVE TYPE SCALE
  // ==========================================

  /// Shortest-side breakpoint below which a viewport is treated as a compact
  /// phone (e.g. iPhone SE at 320–375 dp).
  static const double compactShortestSide = 360.0;

  /// Short viewports (e.g. iPhone SE's 667 dp height) also count as compact,
  /// which keeps stacked content such as onboarding from overflowing.
  static const double compactHeight = 700.0;

  /// Shortest side at which a viewport is considered a tablet (iPad: 768 dp).
  static const double tabletShortestSide = 600.0;

  /// Whether the viewport is a compact phone.
  ///
  /// Tablets are never compact, even in landscape where their height may drop
  /// below [compactHeight].
  static bool isCompact(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (size.shortestSide >= tabletShortestSide) return false;
    return size.shortestSide < compactShortestSide ||
        size.height < compactHeight;
  }

  /// Whether the viewport is a tablet (shortest side >= [tabletShortestSide]).
  static bool isTablet(BuildContext context) =>
      MediaQuery.sizeOf(context).shortestSide >= tabletShortestSide;

  /// The global multiplier applied to base type sizes for the current viewport.
  ///
  /// - Compact phones: `0.88`–`0.92` (gently smaller display/headline text).
  /// - Standard phones (~390 dp wide): `1.0`.
  /// - Tablets: `1.22`–`1.36`, clamped so type feels comfortably proportioned
  ///   on tablets (`~1.28×` on 768 dp iPad) without growing cartoonishly large.
  ///
  /// Uses [MediaQuery.sizeOf] logical pixels, so DPI is handled by Flutter and
  /// no manual `devicePixelRatio` math is required.
  static double scaleFactor(BuildContext context) {
    final size = MediaQuery.sizeOf(context);

    // Tablets: noticeable, clamped upscale.
    if (size.shortestSide >= tabletShortestSide) {
      final growth = ((size.shortestSide - tabletShortestSide) / 424.0)
          .clamp(0.0, 1.0)
          .toDouble();
      return 1.22 + 0.14 * growth;
    }

    // Compact phones: 320 dp and below shrink slightly more than 340–359 dp.
    if (size.shortestSide < 340.0) return 0.88;
    if (size.shortestSide < compactShortestSide) return 0.92;
    if (size.height < compactHeight) return 0.92;

    // Standard phones (~390 dp wide) are the 1.0× baseline.
    return 1.0;
  }

  /// Scales a raw font size for the current viewport.
  ///
  /// Compact phones shrink display/headline sizes more aggressively, while
  /// body, input and label text keep a readable floor (13 dp). Microcopy below
  /// 13 dp (captions/helper text) is left untouched so it stays legible.
  ///
  /// Accessibility text scaling is intentionally *not* folded in here: Flutter
  /// applies [MediaQuery.textScalerOf] on top of this base size when painting
  /// text, so users retain their preferred scaling.
  static double scaledFontSize(BuildContext context, double fontSize) {
    final factor = scaleFactor(context);

    // Standard phones are 1.0×; tablets get the clamped upscale.
    if (factor >= 1.0) return fontSize * factor;

    if (fontSize >= 18.0) {
      final scaled = fontSize * factor;
      return scaled < 16.0 ? 16.0 : scaled;
    }
    if (fontSize >= 13.0) {
      final scaled = fontSize * factor;
      return scaled < 13.0 ? 13.0 : scaled;
    }

    // Microcopy is already small; keep its designed size on compact phones.
    return fontSize;
  }

  /// Returns [style] with its [TextStyle.fontSize] adapted to the viewport.
  ///
  /// This works for every [TextStyle] — Design System tokens as well as custom
  /// overrides such as `AppTypography.displayLg.copyWith(fontSize: 32)` —
  /// because the scaling is applied to the final `fontSize`. Styles without an
  /// explicit font size are returned unchanged.
  static TextStyle responsive(BuildContext context, TextStyle style) {
    final fontSize = style.fontSize;
    if (fontSize == null) return style;
    return style.copyWith(fontSize: scaledFontSize(context, fontSize));
  }
}

/// Convenience extension so any [TextStyle] opts into the centralized
/// responsive scale:
///
/// ```dart
/// AppTypography.displayLg.copyWith(fontSize: 32).responsive(context)
/// ```
extension ResponsiveTypography on TextStyle {
  TextStyle responsive(BuildContext context) =>
      AppTypography.responsive(context, this);
}
