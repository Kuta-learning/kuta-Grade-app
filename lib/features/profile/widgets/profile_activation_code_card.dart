import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/utils/responsive_layout.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../../payments/models/payment_models.dart';
import '../../payments/services/payment_service.dart';

/// Noticeable School Activation Code card directly on the Profile screen
/// so students can enter and redeem their `KUTA-XXXX-XXXX` license key
/// immediately without navigating into Payments.
class ProfileActivationCodeCard extends StatefulWidget {
  final PaymentService? paymentService;

  const ProfileActivationCodeCard({super.key, this.paymentService});

  @override
  State<ProfileActivationCodeCard> createState() =>
      _ProfileActivationCodeCardState();
}

class _ProfileActivationCodeCardState extends State<ProfileActivationCodeCard> {
  final _codeController = TextEditingController();
  PaymentService? _service;
  bool _isRedeeming = false;
  RedeemKeyResult? _redeemResult;
  String? _errorText;

  PaymentService get _resolvedService =>
      _service ??= widget.paymentService ?? PaymentService();

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _redeem() async {
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      setState(() => _errorText = 'Please enter your activation code.');
      return;
    }

    setState(() {
      _isRedeeming = true;
      _errorText = null;
    });

    try {
      final result = await _resolvedService.redeemActivationKey(code);
      if (!mounted) return;
      _codeController.clear();
      setState(() {
        _redeemResult = result;
        _isRedeeming = false;
      });
      AppSnackBar.showSuccess(
        context,
        result.message,
        title: 'License Activated',
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString();
      setState(() {
        _errorText = msg;
        _isRedeeming = false;
      });
      AppSnackBar.showError(context, msg);
    }
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(
      ResponsiveLayout.size(context, 16.0, min: 12.0),
    );
    final fieldRadius = BorderRadius.circular(
      ResponsiveLayout.size(context, 12.0, min: 10.0),
    );
    final buttonHeight = ResponsiveLayout.size(context, 48.0, min: 48.0);
    // Stack the field and button when large accessibility text would squeeze
    // the input to an unusable width.
    final useStackedLayout = MediaQuery.textScalerOf(context).scale(13) > 20;

    final inputField = TextField(
      controller: _codeController,
      textCapitalization: TextCapitalization.characters,
      onChanged: (_) {
        if (_errorText != null) setState(() => _errorText = null);
      },
      onSubmitted: (_) => _isRedeeming ? null : _redeem(),
      style: AppTypography.bodyMdMedium
          .copyWith(
            color: AppColors.textPrimary,
            letterSpacing: 0.5,
          )
          .responsive(context),
      decoration: InputDecoration(
        hintText: 'KUTA-XXXX-XXXX',
        hintStyle: AppTypography.bodyMd
            .copyWith(color: const Color(0xFF94A3B8))
            .responsive(context),
        errorText: _errorText,
        errorMaxLines: 3,
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        contentPadding: ResponsiveLayout.symmetric(
          context,
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: const BorderSide(
            color: AppColors.brandPrimary,
            width: 1.5,
          ),
        ),
      ),
    );

    final activateButton = SizedBox(
      height: buttonHeight,
      child: ElevatedButton(
        onPressed: _isRedeeming ? null : _redeem,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.orange500,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(0, 48),
          padding: ResponsiveLayout.symmetric(context, horizontal: 16),
          shape: RoundedRectangleBorder(borderRadius: fieldRadius),
        ),
        child: _isRedeeming
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Activate',
                  maxLines: 1,
                  style: AppTypography.labelMd
                      .copyWith(
                        fontFamily: AppTypography.fontFamilyPoppins,
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      )
                      .responsive(context),
                ),
              ),
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: radius,
        border: Border.all(
          color: AppColors.brandPrimary.withValues(alpha: 0.25),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.brandPrimary.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: ResponsiveLayout.all(context, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: ResponsiveLayout.size(context, 36.0, min: 34.0),
                height: ResponsiveLayout.size(context, 36.0, min: 34.0),
                decoration: BoxDecoration(
                  color: AppColors.brandPrimary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(
                    ResponsiveLayout.size(context, 10.0, min: 8.0),
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.vpn_key_rounded,
                  color: AppColors.brandPrimary,
                  size: ResponsiveLayout.size(context, 20.0, min: 18.0),
                ),
              ),
              ResponsiveLayout.hGap(context, 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'School Activation Code',
                      style: AppTypography.titleMd
                          .copyWith(
                            fontSize: 15,
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          )
                          .responsive(context),
                    ),
                    Text(
                      'Enter your school code to unlock your package',
                      style: AppTypography.labelMdMedium
                          .copyWith(color: AppColors.textSecondary)
                          .responsive(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
          ResponsiveLayout.vGap(context, 12),
          if (useStackedLayout) ...[
            inputField,
            ResponsiveLayout.vGap(context, 10),
            SizedBox(width: double.infinity, child: activateButton),
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: inputField),
                ResponsiveLayout.hGap(context, 10),
                activateButton,
              ],
            ),
          if (_redeemResult != null) ...[
            ResponsiveLayout.vGap(context, 12),
            Container(
              width: double.infinity,
              padding: ResponsiveLayout.all(context, 12),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: fieldRadius,
                border: Border.all(color: const Color(0xFFA7F3D0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        size: ResponsiveLayout.size(context, 16.0, min: 15.0),
                        color: const Color(0xFF047857),
                      ),
                      ResponsiveLayout.hGap(context, 6),
                      Expanded(
                        child: Text(
                          _redeemResult!.message,
                          style: AppTypography.labelMdSemiBold
                              .copyWith(color: const Color(0xFF065F46))
                              .responsive(context),
                        ),
                      ),
                    ],
                  ),
                  if (_redeemResult!.schoolName != null) ...[
                    ResponsiveLayout.vGap(context, 4),
                    Text(
                      'School: ${_redeemResult!.schoolName}',
                      style: AppTypography.labelMdMedium
                          .copyWith(color: const Color(0xFF047857))
                          .responsive(context),
                    ),
                  ],
                  if (_redeemResult!.summary != null)
                    Text(
                      'Package: ${_redeemResult!.summary}',
                      style: AppTypography.labelMdMedium
                          .copyWith(color: const Color(0xFF047857))
                          .responsive(context),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
