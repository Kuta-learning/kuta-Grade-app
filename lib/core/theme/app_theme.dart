import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../constants/app_colors.dart';

/// Application ThemeData configuration.
class AppTheme {
  /// Status bar styling for screens with light/white top backgrounds
  /// (Splash, Onboarding, and Authentication flows), ensuring dark icons
  /// (time, notifications, network bars, battery) remain readable.
  static const SystemUiOverlayStyle lightSurfaceStatusBar = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
  );

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.mainPrimary,
        primary: AppColors.mainPrimary,
        surface: AppColors.surface,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surface,
        elevation: 0,
        centerTitle: false,
      ),
    );
  }

  AppTheme._();
}
