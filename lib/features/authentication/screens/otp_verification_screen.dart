import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_layout.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../bloc/auth_bloc.dart';
import '../services/auth_service.dart';
import '../widgets/animated_auth_background.dart';

/// Premium 6-digit OTP verification screen matching the Kuta design language.
/// Features dedicated pin boxes, auto-advance, backspace handling, clipboard pasting,
/// 60s countdown resend timer, and connection with the password reset flow.
class OtpVerificationScreen extends StatefulWidget {
  final String email;

  const OtpVerificationScreen({super.key, required this.email});

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  static const int _otpLength = 6;
  final List<TextEditingController> _controllers = List.generate(
    _otpLength,
    (_) => TextEditingController(),
  );
  final List<FocusNode> _focusNodes = List.generate(
    _otpLength,
    (_) => FocusNode(),
  );
  final List<FocusNode> _keyListenerFocusNodes = List.generate(
    _otpLength,
    (_) => FocusNode(),
  );

  bool _isLoading = false;
  bool _isResending = false;

  // Countdown timer
  Timer? _timer;
  int _secondsRemaining = 60;

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  void _startCountdown() {
    _timer?.cancel();
    setState(() => _secondsRemaining = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsRemaining > 0) {
        setState(() => _secondsRemaining--);
      } else {
        timer.cancel();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in _controllers) {
      c.dispose();
    }
    for (final f in _focusNodes) {
      f.dispose();
    }
    for (final kf in _keyListenerFocusNodes) {
      kf.dispose();
    }
    super.dispose();
  }

  String get _currentOtp => _controllers.map((c) => c.text).join();

  void _onDigitChanged(int index, String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');

    // Multi-digit paste / SMS autofill across boxes
    if (digits.length > 2 || (index == 0 && digits.length == _otpLength)) {
      for (int i = 0; i < _otpLength; i++) {
        if (i < digits.length) {
          _controllers[i].text = digits[i];
        }
      }
      final targetIndex = (digits.length >= _otpLength)
          ? _otpLength - 1
          : digits.length;
      _focusNodes[targetIndex].requestFocus();
      if (_currentOtp.length == _otpLength) {
        _handleVerify();
      }
      setState(() {});
      return;
    }

    // Typing a digit into an already-filled box replaces it cleanly.
    if (digits.length == 2) {
      final newDigit = digits[1];
      _controllers[index].value = TextEditingValue(
        text: newDigit,
        selection: const TextSelection.collapsed(offset: 1),
      );
    }

    if (digits.isNotEmpty) {
      if (index < _otpLength - 1) {
        _focusNodes[index + 1].requestFocus();
      } else {
        _focusNodes[index].unfocus();
        if (_currentOtp.length == _otpLength) {
          _handleVerify();
        }
      }
    }
    setState(() {});
  }

  Future<void> _handleVerify() async {
    if (widget.email.trim().isEmpty) {
      AppSnackBar.showError(
        context,
        'Missing email address. Please restart password recovery.',
      );
      return;
    }

    final otp = _currentOtp.trim();
    if (otp.length < _otpLength) {
      AppSnackBar.showError(
        context,
        'Please enter all 6 digits of your verification code.',
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final authBloc = context.read<AuthBloc>();
      final resetToken = await authBloc.authService.verifyOtp(
        email: widget.email,
        otp: otp,
      );

      if (!mounted) return;
      setState(() => _isLoading = false);

      AppSnackBar.showSuccess(
        context,
        'Code verified successfully! Set your new password.',
        title: 'Verified',
      );

      // Navigate to Reset Password Screen with email and resetToken
      context.push(
        '${RouteNames.resetPassword}?email=${Uri.encodeComponent(widget.email)}&token=${Uri.encodeComponent(resetToken)}',
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppSnackBar.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppSnackBar.showError(
        context,
        'Verification failed. Please check the code and try again.',
      );
    }
  }

  Future<void> _handleResend() async {
    if (widget.email.trim().isEmpty) {
      AppSnackBar.showError(
        context,
        'Missing email address. Please restart password recovery.',
      );
      return;
    }
    if (_secondsRemaining > 0 || _isResending) return;

    setState(() => _isResending = true);

    try {
      final authBloc = context.read<AuthBloc>();
      await authBloc.authService.requestPasswordReset(widget.email);

      if (!mounted) return;
      setState(() => _isResending = false);

      // Clear input fields
      for (final c in _controllers) {
        c.clear();
      }
      _focusNodes[0].requestFocus();

      _startCountdown();

      AppSnackBar.showSuccess(
        context,
        'A fresh 6-digit code has been sent to ${widget.email}.',
        title: 'Code Resent',
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _isResending = false);
      AppSnackBar.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isResending = false);
      AppSnackBar.showError(
        context,
        'Could not resend code. Please try again.',
      );
    }
  }

  void _handleBackToLogin() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(RouteNames.login);
    }
  }

  @override
  Widget build(BuildContext context) {
    final formattedTime = '00:${_secondsRemaining.toString().padLeft(2, '0')}';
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
                      phone: 380.0,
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
                          color: const Color(0xFFFDEEE3), // Soft terracotta tint
                          borderRadius: BorderRadius.circular(
                            ResponsiveLayout.size(context, 28.0, min: 22.0),
                          ),
                        ),
                        child: Center(
                          child: Icon(
                            Icons.mark_email_read_outlined,
                            size: ResponsiveLayout.size(
                              context,
                              40.0,
                              min: 30.0,
                            ),
                            color: const Color(0xFF9D4300), // Deep terracotta
                          ),
                        ),
                      ),

                      ResponsiveLayout.vGap(context, 24),

                      // ==========================================
                      // 2. TITLE & SUBTITLE
                      // ==========================================
                      Text(
                        'Enter Verification Code',
                        textAlign: TextAlign.center,
                        style: AppTypography.headlineLg
                            .copyWith(
                              fontSize: 23,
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
                              : 320.0,
                        ),
                        child: Text.rich(
                          TextSpan(
                            style: AppTypography.bodyLg
                                .copyWith(
                                  color: AppColors.authBrown,
                                  fontSize: 14.5,
                                  height: 1.45,
                                )
                                .responsive(context),
                            children: [
                              const TextSpan(
                                text:
                                    "We've sent a 6-digit verification code to ",
                              ),
                              TextSpan(
                                text: widget.email.isNotEmpty
                                    ? widget.email
                                    : 'your email address',
                                style: AppTypography.bodyLg
                                    .copyWith(
                                      fontSize: 14.5,
                                      height: 1.45,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF2563EB),
                                    )
                                    .responsive(context),
                              ),
                              const TextSpan(
                                text: '. Enter it below to continue.',
                              ),
                            ],
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),

                      ResponsiveLayout.vGap(context, 28),

                      // ==========================================
                      // 3. WHITE FORM CARD WITH OTP BOXES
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
                          horizontal: 16.0,
                          vertical: 28.0,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Label: Verification Code
                            Center(
                              child: Text(
                                '6-DIGIT CODE',
                                style: AppTypography.captionSm
                                    .copyWith(
                                      color: AppColors.authBrown.withValues(
                                        alpha: 0.7,
                                      ),
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1.2,
                                      fontSize: 11.5,
                                    )
                                    .responsive(context),
                              ),
                            ),

                            ResponsiveLayout.vGap(context, 16),

                            // 6 Digit Input Boxes
                            _buildOtpBoxes(),

                            ResponsiveLayout.vGap(context, 24),

                            // Resend Code Section
                            Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: _secondsRemaining > 0
                                    ? Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.access_time_rounded,
                                            size: ResponsiveLayout.size(
                                              context,
                                              15.0,
                                              min: 14.0,
                                            ),
                                            color: AppColors.authBrown,
                                          ),
                                          ResponsiveLayout.hGap(context, 5.0),
                                          Text(
                                            "Didn't get code? Resend in $formattedTime",
                                            style: AppTypography.captionSm
                                                .copyWith(
                                                  color: AppColors.authBrown,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w500,
                                                )
                                                .responsive(context),
                                          ),
                                        ],
                                      )
                                    : Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            "Didn't receive code? ",
                                            style: AppTypography.captionSm
                                                .copyWith(
                                                  color: AppColors.authBrown,
                                                  fontSize: 13,
                                                )
                                                .responsive(context),
                                          ),
                                          GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTap: _isResending
                                                ? null
                                                : _handleResend,
                                            child: Padding(
                                              padding:
                                                  ResponsiveLayout.symmetric(
                                                    context,
                                                    horizontal: 4.0,
                                                    vertical: 6.0,
                                                  ),
                                              child: _isResending
                                                  ? const SizedBox(
                                                      width: 14,
                                                      height: 14,
                                                      child:
                                                          CircularProgressIndicator(
                                                            strokeWidth: 2,
                                                            color: Color(
                                                              0xFF2563EB,
                                                            ),
                                                          ),
                                                    )
                                                  : Text(
                                                      'Resend Code',
                                                      style: AppTypography
                                                          .labelMdSemiBold
                                                          .copyWith(
                                                            color: const Color(
                                                              0xFF2563EB,
                                                            ),
                                                            fontSize: 13.5,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                          )
                                                          .responsive(context),
                                                    ),
                                            ),
                                          ),
                                        ],
                                      ),
                              ),
                            ),

                            ResponsiveLayout.vGap(context, 24),

                            // CTA: Verify Button
                            _buildVerifyButton(),
                          ],
                        ),
                      ),

                      ResponsiveLayout.vGap(context, 20),

                      // ==========================================
                      // 4. BACK TO LOGIN LINK
                      // ==========================================
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: (_isLoading || _isResending)
                            ? null
                            : _handleBackToLogin,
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

  /// Builds the six OTP boxes so they always fit the available card width.
  ///
  /// The row measures itself with [LayoutBuilder], distributes the available
  /// width across the digits (with a capped box width on tablets) and keeps the
  /// input height at a tappable size.
  Widget _buildOtpBoxes() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final gap = ResponsiveLayout.size(context, 6.0, min: 4.0);
        final maxRowWidth = math.min(constraints.maxWidth, 360.0);
        final boxHeight = ResponsiveLayout.size(context, 54.0, min: 46.0);
        final boxWidth = ((maxRowWidth - gap * (_otpLength - 1)) / _otpLength)
            .clamp(32.0, 52.0)
            .toDouble();
        final rowWidth = boxWidth * _otpLength + gap * (_otpLength - 1);

        return Center(
          child: SizedBox(
            width: rowWidth,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: List.generate(_otpLength, (index) {
                return SizedBox(
                  width: boxWidth,
                  height: boxHeight,
                  child: _buildOtpDigitBox(index),
                );
              }),
            ),
          ),
        );
      },
    );
  }

  Widget _buildOtpDigitBox(int index) {
    final controller = _controllers[index];
    final focusNode = _focusNodes[index];
    final isFilled = controller.text.isNotEmpty;

    return KeyboardListener(
      focusNode: _keyListenerFocusNodes[index],
      onKeyEvent: (event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.backspace) {
          if (controller.text.isEmpty && index > 0) {
            _controllers[index - 1].clear();
            _focusNodes[index - 1].requestFocus();
            setState(() {});
          }
        }
      },
      child: TextFormField(
        controller: controller,
        focusNode: focusNode,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        style: AppTypography.headlineMd
            .copyWith(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: AppColors.headlineDark,
            )
            .responsive(context),
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          counterText: '',
          filled: true,
          fillColor: isFilled
              ? const Color(0xFFFDEEE3).withValues(alpha: 0.35)
              : AppColors.inputFill,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(
              color: AppColors.borderVariant,
              width: 1.2,
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(
              color: isFilled ? AppColors.orange500 : AppColors.borderVariant,
              width: isFilled ? 1.5 : 1.2,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(
              color: AppColors.orange500,
              width: 2.0,
            ),
          ),
          contentPadding: EdgeInsets.symmetric(
            vertical: ResponsiveLayout.size(context, 12.0, min: 10.0),
          ),
        ),
        onChanged: (val) => _onDigitChanged(index, val),
      ),
    );
  }

  Widget _buildVerifyButton() {
    final isComplete = _currentOtp.length == _otpLength;
    final buttonHeight = ResponsiveLayout.size(context, 50.0, min: 48.0);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: (_isLoading || !isComplete) ? null : _handleVerify,
        borderRadius: BorderRadius.circular(9999),
        child: Ink(
          height: buttonHeight,
          decoration: BoxDecoration(
            color: (_isLoading || !isComplete)
                ? AppColors.orange500.withValues(alpha: 0.5)
                : AppColors.orange500,
            borderRadius: BorderRadius.circular(9999),
            boxShadow: isComplete
                ? const [
                    BoxShadow(
                      color: Color.fromRGBO(249, 115, 22, 0.25),
                      offset: Offset(0, 4),
                      blurRadius: 10,
                    ),
                  ]
                : null,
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
                          'Verify Code',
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
                          Icons.check_circle_outline,
                          size: ResponsiveLayout.size(
                            context,
                            19.0,
                            min: 17.0,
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
