import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_icons.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/app_router.dart';
import '../../../core/router/route_names.dart';
import '../../../core/utils/responsive_layout.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../bloc/auth_bloc.dart';
import '../widgets/animated_auth_background.dart';

/// Registration / Sign Up screen designed to match the Figma CSS specification.
/// Features atmospheric blur glows, glassmorphic registration card,
/// accessible form inputs, grade selector, and authentication navigation.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _handleSignUp() {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    // Input sanitization: collapse internal whitespace for name, lowercase email
    final sanitizedName = _nameController.text.trim().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
    final sanitizedEmail = _emailController.text.trim().toLowerCase();
    final password = _passwordController.text;

    context.read<AuthBloc>().add(
      RegisterRequested(
        name: sanitizedName,
        email: sanitizedEmail,
        password: password,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthBloc, AuthState>(
      listener: (context, state) async {
        if (state is AuthRegisterSuccess) {
          AppSnackBar.showSuccess(
            context,
            'Welcome, ${state.userName}! Please select your grade level to continue.',
            title: 'Account Created',
          );
          // Flow: Registration -> Onboarding (Grade & Stream Selection) -> Login
          context.go(RouteNames.gradeSelection);
        } else if (state is AuthAuthenticated) {
          // Google Sign-Up signs the user in immediately and routes based on
          // whether their academic onboarding is already complete.
          final destination = await AppRouter.resolveInitialRoute();
          if (context.mounted) {
            context.go(destination);
          }
        } else if (state is AuthFailure) {
          AppSnackBar.showError(context, state.message);
        }
      },
      child: BlocBuilder<AuthBloc, AuthState>(
        builder: (context, authState) {
          final isLoading = authState is AuthLoading;
          return Scaffold(
            backgroundColor: AppColors.surfaceApp,
            body: Stack(
              fit: StackFit.expand,
              children: [
                // ==========================================
                // 1. ATMOSPHERIC BACKGROUND GLOWS (ANIMATED)
                // ==========================================
                const AnimatedAuthBackground(),

                // ==========================================
                // 2. MAIN REGISTRATION CONTENT
                // ==========================================
                SafeArea(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: ResponsiveLayout.symmetric(
                        context,
                        horizontal: AppSpacing.space4,
                        vertical: AppSpacing.space8 + AppSpacing.space4,
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          // Forms stay comfortably narrow on tablets instead of
                          // stretching across the full viewport.
                          maxWidth: ResponsiveLayout.contentMaxWidth(
                            context,
                            phone: 358.0,
                            tablet: 460.0,
                          ),
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppColors.surfaceWhite.withValues(
                              alpha: 0.95,
                            ),
                            borderRadius: BorderRadius.circular(
                              ResponsiveLayout.size(context, 24.0),
                            ),
                            border: Border.all(color: AppColors.borderVariant),
                            boxShadow: AppElevation.elevationLg,
                          ),
                          padding: ResponsiveLayout.all(
                            context,
                            AppSpacing.space6,
                          ),
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // --- Header Section ---
                                Text(
                                  'Create your account',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.headlineLg
                                      .copyWith(
                                        color: AppColors.textPrimary,
                                      )
                                      .responsive(context),
                                ),
                                ResponsiveLayout.vGap(context, 4),
                                Text(
                                  'Continue your journey to mastery',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.bodyLg
                                      .copyWith(
                                        color: AppColors.authBrown,
                                      )
                                      .responsive(context),
                                ),

                                ResponsiveLayout.vGap(
                                  context,
                                  AppSpacing.space6,
                                ),
                                // --- Field 1: Full Name ---
                                _buildLabel('Full Name'),
                                ResponsiveLayout.vGap(context, 4),
                                _buildTextInput(
                                  controller: _nameController,
                                  hintText: 'John Doe',
                                  prefixIcon: AppIcons.person,
                                  keyboardType: TextInputType.name,
                                  validator: (val) {
                                    if (val == null || val.trim().isEmpty) {
                                      return 'Please enter your full name';
                                    }
                                    final trimmed = val.trim();
                                    if (trimmed.length < 2) {
                                      return 'Name must be at least 2 characters';
                                    }
                                    if (trimmed.length > 50) {
                                      return 'Name must be 50 characters or fewer';
                                    }
                                    final nameRegex = RegExp(
                                      r"^[a-zA-Z\s\-'.]+$",
                                    );
                                    if (!nameRegex.hasMatch(trimmed)) {
                                      return 'Name should only contain letters and spaces';
                                    }
                                    return null;
                                  },
                                ),

                                ResponsiveLayout.vGap(
                                  context,
                                  AppSpacing.space4,
                                ),
                                // --- Field 2: Email Address ---
                                _buildLabel('Email Address'),
                                ResponsiveLayout.vGap(context, 4),
                                _buildTextInput(
                                  controller: _emailController,
                                  hintText: 'student@example.com',
                                  prefixIcon: AppIcons.email,
                                  keyboardType: TextInputType.emailAddress,
                                  validator: (val) {
                                    if (val == null || val.trim().isEmpty) {
                                      return 'Please enter your email';
                                    }
                                    final emailRegex = RegExp(
                                      r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
                                    );
                                    if (!emailRegex.hasMatch(val.trim())) {
                                      return 'Please enter a valid email address';
                                    }
                                    return null;
                                  },
                                ),

                                ResponsiveLayout.vGap(
                                  context,
                                  AppSpacing.space4,
                                ),
                                // --- Field 4: Password ---
                                _buildLabel('Password'),
                                ResponsiveLayout.vGap(context, 4),
                                _buildPasswordInput(),
                                ResponsiveLayout.vGap(context, 4),
                                Padding(
                                  padding: ResponsiveLayout.symmetric(
                                    context,
                                    horizontal: AppSpacing.space1,
                                  ),
                                  child: Text(
                                    'Minimum 8 characters with a mix of letters and numbers.',
                                    style: AppTypography.captionSm.responsive(
                                      context,
                                    ),
                                  ),
                                ),

                                ResponsiveLayout.vGap(context, 28),

                                // --- CTA: Sign Up Button ---
                                _buildSignUpButton(isLoading: isLoading),

                                ResponsiveLayout.vGap(context, 16),

                                // --- Divider between Sign Up and Google ---
                                Row(
                                  children: [
                                    const Expanded(
                                      child: Divider(
                                        color: AppColors.borderVariant,
                                        height: 1,
                                        thickness: 1,
                                      ),
                                    ),
                                    Padding(
                                      padding: ResponsiveLayout.symmetric(
                                        context,
                                        horizontal: AppSpacing.space4,
                                      ),
                                      child: Text(
                                        'or',
                                        style: AppTypography.labelMdMedium
                                            .copyWith(
                                              color: AppColors
                                                  .inputPlaceholder,
                                            )
                                            .responsive(context),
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
                                ),

                                ResponsiveLayout.vGap(context, 16),

                                // --- Sign Up with Google Button ---
                                _buildGoogleSignUpButton(isLoading: isLoading),

                                ResponsiveLayout.vGap(
                                  context,
                                  AppSpacing.space6,
                                ),
                                // --- Footer: Divider, Login Link & Trust Badge ---
                                const Divider(
                                  color: AppColors.borderVariant,
                                  height: 1,
                                  thickness: 1,
                                ),

                                ResponsiveLayout.vGap(
                                  context,
                                  AppSpacing.space6,
                                ),
                                // Already have an account? Login Screen
                                Wrap(
                                  alignment: WrapAlignment.center,
                                  crossAxisAlignment:
                                      WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      'Already have an account? ',
                                      style: AppTypography.labelMdMedium
                                          .copyWith(
                                            color: AppColors.authBrown,
                                          )
                                          .responsive(context),
                                    ),
                                    GestureDetector(
                                      onTap: () =>
                                          context.push(RouteNames.login),
                                      child: Text(
                                        'Login',
                                        style: AppTypography
                                            .labelMdSemiBold
                                            .responsive(context),
                                      ),
                                    ),
                                  ],
                                ),

                                ResponsiveLayout.vGap(
                                  context,
                                  AppSpacing.space4,
                                ),
                                // SAFE & SECURE Badge
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: ResponsiveLayout.size(
                                          context,
                                          32.0,
                                        ),
                                        height: 1,
                                        color: AppColors.borderVariant,
                                      ),
                                      ResponsiveLayout.hGap(context, 12.0),
                                      Text(
                                        'SAFE & SECURE',
                                        style: AppTypography.captionBold
                                            .copyWith(
                                              color: AppColors.authBrown
                                                  .withValues(alpha: 0.4),
                                            )
                                            .responsive(context),
                                      ),
                                      ResponsiveLayout.hGap(context, 12.0),
                                      Container(
                                        width: ResponsiveLayout.size(
                                          context,
                                          32.0,
                                        ),
                                        height: 1,
                                        color: AppColors.borderVariant,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Padding(
      padding: ResponsiveLayout.symmetric(
        context,
        horizontal: AppSpacing.space1,
      ),
      child: Text(
        text,
        style: AppTypography.labelMd
            .copyWith(color: AppColors.authBrown)
            .responsive(context),
      ),
    );
  }

  Widget _buildTextInput({
    required TextEditingController controller,
    required String hintText,
    required IconData prefixIcon,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
  }) {
    final iconSize = ResponsiveLayout.size(context, 20.0, min: 18.0);

    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      validator: validator,
      style: AppTypography.bodyXl.responsive(context),
      decoration: InputDecoration(
        filled: true,
        fillColor: AppColors.inputFill,
        hintText: hintText,
        hintStyle: AppTypography.bodyXl
            .copyWith(
              color: AppColors.inputPlaceholder,
            )
            .responsive(context),
        prefixIcon: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: ResponsiveLayout.size(context, 12.0),
          ),
          child: Icon(
            prefixIcon,
            color: AppColors.authIconBrown,
            size: iconSize,
          ),
        ),
        prefixIconConstraints: BoxConstraints(
          minWidth: ResponsiveLayout.size(context, 40.0, min: 36.0),
          minHeight: 20,
        ),
        border: OutlineInputBorder(
          borderRadius: AppRadius.roundedLg,
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.roundedLg,
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.roundedLg,
          borderSide: const BorderSide(color: AppColors.mainAccent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppRadius.roundedLg,
          borderSide: const BorderSide(color: AppColors.error, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AppRadius.roundedLg,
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
      validator: (val) {
        if (val == null || val.isEmpty) {
          return 'Please enter a password';
        }
        if (val.length < 8) {
          return 'Password must be at least 8 characters';
        }
        if (!RegExp(r'[a-zA-Z]').hasMatch(val)) {
          return 'Password must contain at least one letter';
        }
        if (!RegExp(r'[0-9]').hasMatch(val)) {
          return 'Password must contain at least one number';
        }
        return null;
      },
      style: AppTypography.bodyXl.responsive(context),
      decoration: InputDecoration(
        filled: true,
        fillColor: AppColors.inputFill,
        hintText: '••••••••',
        hintStyle: AppTypography.bodyXl
            .copyWith(
              color: AppColors.inputPlaceholder,
            )
            .responsive(context),
        prefixIcon: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: ResponsiveLayout.size(context, 12.0),
          ),
          child: Icon(
            AppIcons.lock,
            color: AppColors.authIconBrown,
            size: iconSize,
          ),
        ),
        prefixIconConstraints: BoxConstraints(
          minWidth: ResponsiveLayout.size(context, 40.0, min: 36.0),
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
          borderRadius: AppRadius.roundedLg,
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.roundedLg,
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.roundedLg,
          borderSide: const BorderSide(color: AppColors.mainAccent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppRadius.roundedLg,
          borderSide: const BorderSide(color: AppColors.error, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AppRadius.roundedLg,
          borderSide: const BorderSide(color: AppColors.error, width: 1.5),
        ),
        contentPadding: EdgeInsets.symmetric(
          horizontal: ResponsiveLayout.size(context, 16.0),
          vertical: ResponsiveLayout.size(context, 14.0, min: 12.0),
        ),
      ),
    );
  }

  Widget _buildSignUpButton({bool isLoading = false}) {
    final buttonHeight = ResponsiveLayout.size(context, 52.0, min: 48.0);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isLoading ? null : _handleSignUp,
        borderRadius: BorderRadius.circular(9999),
        child: Ink(
          height: buttonHeight,
          decoration: BoxDecoration(
            color: isLoading
                ? AppColors.orange500.withValues(alpha: 0.7)
                : AppColors.orange500,
            borderRadius: BorderRadius.circular(9999),
            boxShadow: AppElevation.elevation1,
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
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Sign Up',
                          style: AppTypography.labelMd
                              .copyWith(
                                color: AppColors.surfaceWhite,
                              )
                              .responsive(context),
                        ),
                        ResponsiveLayout.hGap(context, 8.0),
                        Icon(
                          AppIcons.arrowForward,
                          size: ResponsiveLayout.size(
                            context,
                            16.0,
                            min: 15.0,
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

  Widget _buildGoogleSignUpButton({required bool isLoading}) {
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
                    'Sign up with Google',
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
