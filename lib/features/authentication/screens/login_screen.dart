import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_icons.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_layout.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../bloc/auth_bloc.dart';
import '../utils/auth_validators.dart';
import '../widgets/animated_auth_background.dart';

/// Unified Login Screen designed to match the reference design.
/// Features a sky-blue to warm-peach vertical gradient, an elevated white card,
/// accessible form inputs with icons, validation, authentication Bloc integration,
/// and responsive layout.
class LoginScreen extends StatefulWidget {
  final String? prefillEmail;
  final bool isJustRegistered;

  const LoginScreen({
    super.key,
    this.prefillEmail,
    this.isJustRegistered = false,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    if (widget.prefillEmail != null && widget.prefillEmail!.trim().isNotEmpty) {
      _emailController.text = widget.prefillEmail!.trim();
    }
    if (widget.isJustRegistered) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        AppSnackBar.showSuccess(
          context,
          'Account created! Log in with your credentials to continue.',
          title: 'Account Ready',
        );
      });
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _handleLogin() {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    // Input sanitization: lowercase and trim email, trim password
    final sanitizedEmail = _emailController.text.trim().toLowerCase();
    final sanitizedPassword = _passwordController.text;

    context.read<AuthBloc>().add(
          LoginRequested(
            email: sanitizedEmail,
            password: sanitizedPassword,
          ),
        );
  }

  void _handleForgotPassword() {
    context.push(RouteNames.forgotPassword);
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthBloc, AuthState>(
      listener: (context, state) async {
        if (state is AuthAuthenticated) {
          final destination = await AppRouter.resolveInitialRoute();
          if (context.mounted) {
            context.go(destination);
          }
        } else if (state is AuthFailure) {
          AppSnackBar.showError(context, state.message);
        }
      },
      child: BlocBuilder<AuthBloc, AuthState>(
        builder: (context, state) {
          final isLoading = state is AuthLoading;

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
                          // Forms stay comfortably narrow on tablets instead of
                          // stretching across the full viewport.
                          maxWidth: ResponsiveLayout.contentMaxWidth(
                            context,
                            phone: 360.0,
                            tablet: 460.0,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // ==========================================
                            // MAIN WHITE CARD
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
                              padding: ResponsiveLayout.symmetric(
                                context,
                                horizontal: 24.0,
                                vertical: 32.0,
                              ),
                              child: Form(
                                key: _formKey,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    // --- Header Section ---
                                    Text(
                                      'Welcome Back',
                                      textAlign: TextAlign.center,
                                      style: AppTypography.headlineLg
                                          .copyWith(
                                            fontSize: 23,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.headlineDark,
                                          )
                                          .responsive(context),
                                    ),
                                    ResponsiveLayout.vGap(context, 6),
                                    Text(
                                      'Continue your journey to mastery',
                                      textAlign: TextAlign.center,
                                      style: AppTypography.bodyLg
                                          .copyWith(
                                            color: AppColors.authBrown,
                                            fontSize: 14.5,
                                          )
                                          .responsive(context),
                                    ),

                                    ResponsiveLayout.vGap(context, 28),

                                    // --- Email Field ---
                                    _buildLabel('Email Address'),
                                    ResponsiveLayout.vGap(context, 8),
                                    _buildEmailInput(),

                                    ResponsiveLayout.vGap(context, 18),

                                    // --- Password Field ---
                                    _buildLabel('Password'),
                                    ResponsiveLayout.vGap(context, 8),
                                    _buildPasswordInput(),

                                    ResponsiveLayout.vGap(context, 6),
                                    // Helper text below password
                                    Padding(
                                      padding: ResponsiveLayout.symmetric(
                                        context,
                                        horizontal: 2.0,
                                      ),
                                      child: Text(
                                        'Minimum 8 characters with a mix of letters and numbers.',
                                        style: AppTypography.captionSm
                                            .copyWith(
                                              color: AppColors.authBrown
                                                  .withValues(alpha: 0.8),
                                              fontSize: 11,
                                            )
                                            .responsive(context),
                                      ),
                                    ),

                                    ResponsiveLayout.vGap(context, 14),

                                    // --- Forgot Password Link ---
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: isLoading
                                            ? null
                                            : _handleForgotPassword,
                                        child: Padding(
                                          padding: ResponsiveLayout.symmetric(
                                            context,
                                            horizontal: 4.0,
                                            vertical: 6.0,
                                          ),
                                          child: Text(
                                            'Forgot Password?',
                                            style: AppTypography.labelMdSemiBold
                                                .copyWith(
                                                  color: const Color(
                                                    0xFF2563EB,
                                                  ),
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w600,
                                                )
                                                .responsive(context),
                                          ),
                                        ),
                                      ),
                                    ),

                                    ResponsiveLayout.vGap(context, 20),

                                    // --- Login Button ---
                                    _buildLoginButton(isLoading: isLoading),

                                    ResponsiveLayout.vGap(context, 24),

                                    // --- Divider Row: "or continue with" ---
                                    LayoutBuilder(
                                      builder: (context, constraints) {
                                        // Cap the label width so huge text
                                        // scales cannot squeeze the dividers
                                        // into an overflow.
                                        final labelMaxWidth =
                                            constraints.maxWidth * 0.55;
                                        return Row(
                                          children: [
                                            const Expanded(
                                              child: Divider(
                                                color: AppColors.borderVariant,
                                                height: 1,
                                                thickness: 1,
                                              ),
                                            ),
                                            ConstrainedBox(
                                              constraints: BoxConstraints(
                                                maxWidth: labelMaxWidth,
                                              ),
                                              child: Padding(
                                                padding:
                                                    ResponsiveLayout.symmetric(
                                                  context,
                                                  horizontal: 14.0,
                                                ),
                                                child: FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Text(
                                                    'or continue with',
                                                    style: AppTypography
                                                        .labelMdMedium
                                                        .copyWith(
                                                          color: AppColors
                                                              .authBrown
                                                              .withValues(
                                                                alpha: 0.75,
                                                              ),
                                                          fontSize: 12,
                                                        )
                                                        .responsive(context),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const Expanded(
                                              child: Divider(
                                                color: AppColors.borderVariant,
                                                height: 1,
                                                thickness: 1,
                                              ),
                                            ),
                                          ],
                                        );
                                      },
                                    ),

                                    ResponsiveLayout.vGap(context, 20),

                                    // --- Sign in with Google Button ---
                                    _buildGoogleSignInButton(
                                      isLoading: isLoading,
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            ResponsiveLayout.vGap(context, 32),

                            // ==========================================
                            // FOOTER: Don't have an account? Sign up for free
                            // ==========================================
                            Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  "Don't have an account? ",
                                  style: AppTypography.bodyMd
                                      .copyWith(
                                        color: AppColors.authBrown,
                                        fontSize: 14,
                                      )
                                      .responsive(context),
                                ),
                                GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: isLoading
                                      ? null
                                      : () => context.push(RouteNames.register),
                                  child: Padding(
                                    padding: ResponsiveLayout.symmetric(
                                      context,
                                      horizontal: 4.0,
                                      vertical: 6.0,
                                    ),
                                    child: Text(
                                      'Sign up for free',
                                      style: AppTypography.labelMdSemiBold
                                          .copyWith(
                                            color: const Color(0xFF2563EB),
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                          )
                                          .responsive(context),
                                    ),
                                  ),
                                ),
                              ],
                            ),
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
        },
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

  Widget _buildEmailInput() {
    final iconSize = ResponsiveLayout.size(context, 20.0, min: 18.0);

    return TextFormField(
      controller: _emailController,
      keyboardType: TextInputType.emailAddress,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.email],
      style: AppTypography.bodyXl
          .copyWith(fontSize: 15)
          .responsive(context),
      validator: AuthValidators.validateEmail,
      decoration: InputDecoration(
        filled: true,
        fillColor: AppColors.inputFill,
        hintText: 'student@example.com',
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
            AppIcons.email,
            color: AppColors.authIconBrown,
            size: iconSize,
          ),
        ),
        prefixIconConstraints: BoxConstraints(
          minWidth: ResponsiveLayout.size(context, 44.0, min: 40.0),
          minHeight: 20,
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
          borderSide: const BorderSide(color: AppColors.mainAccent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.error, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.error, width: 1.5),
        ),
        contentPadding: EdgeInsets.symmetric(
          horizontal: ResponsiveLayout.size(context, 16.0),
          vertical: ResponsiveLayout.size(context, 14.0, min: 12.0),
        ),
      ),
    );
  }

  Widget _buildPasswordInput() {
    final iconSize = ResponsiveLayout.size(context, 20.0, min: 18.0);

    return TextFormField(
      controller: _passwordController,
      obscureText: _obscurePassword,
      textInputAction: TextInputAction.done,
      onFieldSubmitted: (_) => _handleLogin(),
      autofillHints: const [AutofillHints.password],
      style: AppTypography.bodyXl
          .copyWith(fontSize: 15)
          .responsive(context),
      validator: AuthValidators.validateLoginPassword,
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
            _obscurePassword ? AppIcons.visibility : AppIcons.visibilityOff,
            color: AppColors.authBrown,
            size: iconSize,
          ),
          onPressed: () {
            setState(() {
              _obscurePassword = !_obscurePassword;
            });
          },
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
          borderSide: const BorderSide(color: AppColors.mainAccent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.error, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.error, width: 1.5),
        ),
        contentPadding: EdgeInsets.symmetric(
          horizontal: ResponsiveLayout.size(context, 16.0),
          vertical: ResponsiveLayout.size(context, 14.0, min: 12.0),
        ),
      ),
    );
  }

  Widget _buildLoginButton({bool isLoading = false}) {
    final buttonHeight = ResponsiveLayout.size(context, 50.0, min: 48.0);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isLoading ? null : _handleLogin,
        borderRadius: BorderRadius.circular(9999),
        child: Ink(
          height: buttonHeight,
          decoration: BoxDecoration(
            color: isLoading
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
            child: isLoading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: AppColors.surfaceWhite,
                    ),
                  )
                : Text(
                    'Login',
                    style: AppTypography.labelMd
                        .copyWith(
                          color: AppColors.surfaceWhite,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        )
                        .responsive(context),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildGoogleSignInButton({required bool isLoading}) {
    final buttonHeight = ResponsiveLayout.size(context, 52.0, min: 48.0);
    final googleIconSize = ResponsiveLayout.size(context, 20.0, min: 18.0);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isLoading
            ? null
            : () => context
                  .read<AuthBloc>()
                  .add(const GoogleSignInRequested()),
        borderRadius: BorderRadius.circular(9999),
        child: Ink(
          height: buttonHeight,
          decoration: BoxDecoration(
            color: AppColors.surfaceWhite,
            borderRadius: BorderRadius.circular(9999),
            border: Border.all(color: AppColors.borderVariant, width: 1),
            boxShadow: AppElevation.elevation1,
          ),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SvgPicture.asset(
                    AppIcons.googleSvg,
                    width: googleIconSize,
                    height: googleIconSize,
                  ),
                  ResponsiveLayout.hGap(context, 10.0),
                  Text(
                    'Sign in with Google',
                    style: AppTypography.labelMd.responsive(context),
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
