import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_icons.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_layout.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../bloc/auth_bloc.dart';
import '../services/auth_service.dart';
import '../utils/auth_validators.dart';
import '../widgets/animated_auth_background.dart';

/// Screen allowing the user to enter and confirm their new password
/// after successfully verifying their OTP.
class ResetPasswordScreen extends StatefulWidget {
  final String email;
  final String resetToken;

  const ResetPasswordScreen({
    super.key,
    required this.email,
    required this.resetToken,
  });

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isLoading = false;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleResetPassword() async {
    if (widget.email.trim().isEmpty || widget.resetToken.trim().isEmpty) {
      AppSnackBar.showError(
        context,
        'Reset session expired or incomplete. Please request a new code.',
      );
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isLoading = true);

    try {
      final authBloc = context.read<AuthBloc>();
      await authBloc.authService.resetPassword(
        email: widget.email,
        resetToken: widget.resetToken,
        newPassword: _passwordController.text,
      );

      if (!mounted) return;
      setState(() => _isLoading = false);

      AppSnackBar.showSuccess(
        context,
        'Your password has been reset successfully! Please log in.',
        title: 'Password Updated',
      );

      // Navigate back to login
      context.go(RouteNames.login);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppSnackBar.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppSnackBar.showError(
        context,
        'Failed to update password. Please try again.',
      );
    }
  }

  void _handleBackToLogin() {
    context.go(RouteNames.login);
  }

  @override
  Widget build(BuildContext context) {
    final badgeSize = ResponsiveLayout.size(context, 80.0, min: 64.0);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.lightSurfaceStatusBar,
      child: Scaffold(
        backgroundColor: AppColors.surfaceApp,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const AnimatedAuthBackground(),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                padding: ResponsiveLayout.symmetric(
                  context,
                  horizontal: 20.0,
                  vertical: 24.0,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    // Keep the form proportional on tablet viewports.
                    maxWidth: ResponsiveLayout.contentMaxWidth(
                      context,
                      phone: 360.0,
                      tablet: 460.0,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ResponsiveLayout.vGap(context, 16),

                      // ==========================================
                      // 1. TOP BADGE SQUIRCLE
                      // ==========================================
                      Container(
                        width: badgeSize,
                        height: badgeSize,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFDEEE3),
                          borderRadius: BorderRadius.circular(
                            ResponsiveLayout.size(context, 28.0, min: 22.0),
                          ),
                        ),
                        child: Center(
                          child: Icon(
                            Icons.lock_reset_rounded,
                            size: ResponsiveLayout.size(
                              context,
                              42.0,
                              min: 32.0,
                            ),
                            color: const Color(0xFF9D4300),
                          ),
                        ),
                      ),

                      ResponsiveLayout.vGap(context, 24),

                      // ==========================================
                      // 2. TITLE & SUBTITLE
                      // ==========================================
                      Text(
                        'Create New Password',
                        textAlign: TextAlign.center,
                        style: AppTypography.headlineLg
                            .copyWith(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: AppColors.headlineDark,
                              letterSpacing: -0.4,
                            )
                            .responsive(context),
                      ),

                      ResponsiveLayout.vGap(context, 10),

                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: ResponsiveLayout.isTablet(context)
                              ? 380.0
                              : 300.0,
                        ),
                        child: Text(
                          'Your new password must be at least 8 characters with a mix of letters and numbers.',
                          textAlign: TextAlign.center,
                          style: AppTypography.bodyLg
                              .copyWith(
                                color: AppColors.authBrown,
                                fontSize: 14.5,
                                height: 1.45,
                              )
                              .responsive(context),
                        ),
                      ),

                      ResponsiveLayout.vGap(context, 28),

                      // ==========================================
                      // 3. WHITE FORM CARD
                      // ==========================================
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.surfaceWhite,
                          borderRadius: BorderRadius.circular(
                            ResponsiveLayout.size(context, 24.0),
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color.fromRGBO(0, 0, 0, 0.05),
                              blurRadius: 20,
                              offset: Offset(0, 8),
                            ),
                          ],
                        ),
                        padding: ResponsiveLayout.all(context, 24.0),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Label: New Password
                              _buildLabel('New Password'),
                              ResponsiveLayout.vGap(context, 8),
                              _buildPasswordField(
                                controller: _passwordController,
                                isObscured: _obscurePassword,
                                onToggleObscure: () {
                                  setState(() {
                                    _obscurePassword = !_obscurePassword;
                                  });
                                },
                                validator: (val) =>
                                    AuthValidators.validateStrongPassword(
                                      val,
                                      emptyMessage:
                                          'Please enter a new password',
                                    ),
                              ),

                              ResponsiveLayout.vGap(context, 18),

                              // Label: Confirm Password
                              _buildLabel('Confirm Password'),
                              ResponsiveLayout.vGap(context, 8),
                              _buildPasswordField(
                                controller: _confirmPasswordController,
                                isObscured: _obscureConfirmPassword,
                                onToggleObscure: () {
                                  setState(() {
                                    _obscureConfirmPassword =
                                        !_obscureConfirmPassword;
                                  });
                                },
                                validator: (val) =>
                                    AuthValidators.validateConfirmPassword(
                                      val,
                                      _passwordController.text,
                                    ),
                              ),

                              ResponsiveLayout.vGap(context, 24),

                              // CTA: Reset Password Button
                              _buildSubmitButton(),
                            ],
                          ),
                        ),
                      ),

                      ResponsiveLayout.vGap(context, 20),

                      // ==========================================
                      // 4. BACK TO LOGIN LINK
                      // ==========================================
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _isLoading ? null : _handleBackToLogin,
                        child: Padding(
                          padding: ResponsiveLayout.symmetric(
                            context,
                            vertical: 10.0,
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.arrow_back_rounded,
                                  size: ResponsiveLayout.size(
                                    context,
                                    18.0,
                                    min: 16.0,
                                  ),
                                  color: const Color(0xFF2563EB),
                                ),
                                ResponsiveLayout.hGap(context, 6.0),
                                Text(
                                  'Back to Login',
                                  style: AppTypography.labelMdSemiBold
                                      .copyWith(
                                        color: const Color(0xFF2563EB),
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      )
                                      .responsive(context),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      ResponsiveLayout.vGap(context, 32),

                      // ==========================================
                      // 5. FOOTER COPYRIGHT
                      // ==========================================
                      Text(
                        '© 2026 Kuta Learning. All rights reserved.',
                        textAlign: TextAlign.center,
                        style: AppTypography.captionSm
                            .copyWith(
                              color:
                                  AppColors.textSecondary.withValues(alpha: 0.7),
                              fontSize: 12,
                            )
                            .responsive(context),
                      ),

                      ResponsiveLayout.vGap(context, 8),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Padding(
      padding: ResponsiveLayout.symmetric(context, horizontal: 2.0),
      child: Text(
        text,
        style: AppTypography.labelMd
            .copyWith(
              color: AppColors.authBrown,
              fontWeight: FontWeight.w600,
              fontSize: 14,
            )
            .responsive(context),
      ),
    );
  }

  Widget _buildPasswordField({
    required TextEditingController controller,
    required bool isObscured,
    required VoidCallback onToggleObscure,
    required String? Function(String?) validator,
  }) {
    final iconSize = ResponsiveLayout.size(context, 20.0, min: 18.0);

    return TextFormField(
      controller: controller,
      obscureText: isObscured,
      textInputAction: TextInputAction.done,
      style: AppTypography.bodyXl
          .copyWith(fontSize: 15)
          .responsive(context),
      validator: validator,
      decoration: InputDecoration(
        filled: true,
        fillColor: AppColors.inputFill,
        hintText: '••••••••',
        hintStyle: AppTypography.bodyXl
            .copyWith(
              color: AppColors.inputPlaceholder,
              fontSize: 15,
            )
            .responsive(context),
        prefixIcon: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: ResponsiveLayout.size(context, 14.0),
          ),
          child: Icon(
            AppIcons.lock,
            color: AppColors.authIconBrown,
            size: iconSize,
          ),
        ),
        prefixIconConstraints: BoxConstraints(
          minWidth: ResponsiveLayout.size(context, 44.0, min: 40.0),
          minHeight: 20,
        ),
        suffixIcon: IconButton(
          icon: Icon(
            isObscured ? AppIcons.visibility : AppIcons.visibilityOff,
            color: AppColors.authBrown,
            size: iconSize,
          ),
          onPressed: onToggleObscure,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: AppColors.mainAccent,
            width: 1.5,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: AppColors.error,
            width: 1.5,
          ),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: AppColors.error,
            width: 1.5,
          ),
        ),
        contentPadding: EdgeInsets.symmetric(
          horizontal: ResponsiveLayout.size(context, 16.0),
          vertical: ResponsiveLayout.size(context, 14.0, min: 12.0),
        ),
      ),
    );
  }

  Widget _buildSubmitButton() {
    final buttonHeight = ResponsiveLayout.size(context, 50.0, min: 48.0);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _isLoading ? null : _handleResetPassword,
        borderRadius: BorderRadius.circular(9999),
        child: Ink(
          height: buttonHeight,
          decoration: BoxDecoration(
            color: _isLoading
                ? AppColors.orange500.withValues(alpha: 0.7)
                : AppColors.orange500,
            borderRadius: BorderRadius.circular(9999),
            boxShadow: const [
              BoxShadow(
                color: Color.fromRGBO(249, 115, 22, 0.25),
                offset: Offset(0, 4),
                blurRadius: 10,
              ),
            ],
          ),
          child: Center(
            child: _isLoading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: AppColors.surfaceWhite,
                    ),
                  )
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Reset Password',
                          style: AppTypography.labelMd
                              .copyWith(
                                color: AppColors.surfaceWhite,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w600,
                              )
                              .responsive(context),
                        ),
                        ResponsiveLayout.hGap(context, 8.0),
                        Icon(
                          Icons.check_rounded,
                          size: ResponsiveLayout.size(
                            context,
                            20.0,
                            min: 18.0,
                          ),
                          color: AppColors.surfaceWhite,
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
