import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../constants/app_typography.dart';

/// Lightweight responsive helpers shared by the onboarding and authentication
/// flows.
///
/// Typography scaling lives in [AppTypography] (so every custom font size can
/// opt in with `.responsive(context)`); this helper covers non-text dimensions
/// — paddings, gaps, icons, radii and button heights — which only need to
/// shrink on compact phones and stay neutral everywhere else.
class ResponsiveLayout {
  // Prevent instantiation
  ResponsiveLayout._();

  /// Whether the viewport is a compact phone.
  static bool isCompact(BuildContext context) =>
      AppTypography.isCompact(context);

  /// Whether the viewport is a tablet.
  static bool isTablet(BuildContext context) => AppTypography.isTablet(context);

  /// Multiplier for layout dimensions on compact phones. Never upscales, so
  /// tablets keep their intended proportions.
  static double _compactFactor(BuildContext context) {
    if (!isCompact(context)) return 1.0;
    final shortestSide = MediaQuery.sizeOf(context).shortestSide;
    if (shortestSide < 340.0) return 0.85;
    return 0.92;
  }

  /// Scales a non-text dimension (spacing, icon size, button height, radius).
  ///
  /// [min] enforces an accessibility floor (e.g. 48 dp touch targets) when the
  /// compact scale would otherwise shrink a value too far.
  static double size(BuildContext context, double value, {double? min}) {
    final scaled = value * _compactFactor(context);
    if (min == null) return scaled;
    return math.max(scaled, min);
  }

  /// Responsive [EdgeInsets.symmetric].
  static EdgeInsets symmetric(
    BuildContext context, {
    double horizontal = 0,
    double vertical = 0,
  }) {
    return EdgeInsets.symmetric(
      horizontal: size(context, horizontal),
      vertical: size(context, vertical),
    );
  }

  /// Responsive [EdgeInsets.all].
  static EdgeInsets all(BuildContext context, double value) =>
      EdgeInsets.all(size(context, value));

  /// Responsive [EdgeInsets.only].
  static EdgeInsets only(
    BuildContext context, {
    double left = 0,
    double top = 0,
    double right = 0,
    double bottom = 0,
  }) {
    return EdgeInsets.only(
      left: size(context, left),
      top: size(context, top),
      right: size(context, right),
      bottom: size(context, bottom),
    );
  }

  /// Responsive vertical gap.
  static SizedBox vGap(BuildContext context, double height) =>
      SizedBox(height: size(context, height));

  /// Responsive horizontal gap.
  static SizedBox hGap(BuildContext context, double width) =>
      SizedBox(width: size(context, width));

  /// Maximum width for a single column of content (forms, cards and CTAs) so
  /// wide tablet viewports keep well-proportioned content instead of
  /// stretching edge-to-edge.
  static double contentMaxWidth(
    BuildContext context, {
    double phone = 360.0,
    double tablet = 460.0,
  }) {
    return isTablet(context) ? tablet : phone;
  }
}
