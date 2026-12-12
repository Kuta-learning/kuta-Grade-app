import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';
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
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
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
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.brandPrimary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.vpn_key_rounded,
                  color: AppColors.brandPrimary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'School Activation Code',
                      style: AppTypography.titleMd.copyWith(
                        fontSize: 15,
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Enter your school code to unlock your package',
                      style: AppTypography.labelMdMedium.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _codeController,
                  textCapitalization: TextCapitalization.characters,
                  onChanged: (_) {
                    if (_errorText != null) setState(() => _errorText = null);
                  },
                  onSubmitted: (_) => _isRedeeming ? null : _redeem(),
                  style: AppTypography.bodyMdMedium.copyWith(
                    color: AppColors.textPrimary,
                    letterSpacing: 0.5,
                  ),
                  decoration: InputDecoration(
                    hintText: 'KUTA-XXXX-XXXX',
                    hintStyle: AppTypography.bodyMd.copyWith(
                      color: const Color(0xFF94A3B8),
                    ),
                    errorText: _errorText,
                    isDense: true,
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: AppColors.brandPrimary,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: 46,
                child: ElevatedButton(
                  onPressed: _isRedeeming ? null : _redeem,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.orange500,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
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
                      : Text(
                          'Activate',
                          style: AppTypography.labelMd.copyWith(
                            fontFamily: AppTypography.fontFamilyPoppins,
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
            ],
          ),
          if (_redeemResult != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFA7F3D0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 16,
                        color: Color(0xFF047857),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _redeemResult!.message,
                          style: AppTypography.labelMdSemiBold.copyWith(
                            color: const Color(0xFF065F46),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_redeemResult!.schoolName != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'School: ${_redeemResult!.schoolName}',
                      style: AppTypography.labelMdMedium.copyWith(
                        color: const Color(0xFF047857),
                      ),
                    ),
                  ],
                  if (_redeemResult!.summary != null)
                    Text(
                      'Package: ${_redeemResult!.summary}',
                      style: AppTypography.labelMdMedium.copyWith(
                        color: const Color(0xFF047857),
                      ),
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
