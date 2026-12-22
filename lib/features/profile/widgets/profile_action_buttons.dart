import 'package:flutter/material.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/utils/responsive_layout.dart';

/// Action buttons row: Edit Profile (outlined blue) and
/// Payments (filled orange CTA).
class ProfileActionButtons extends StatelessWidget {
  final VoidCallback? onEditProfile;
  final VoidCallback? onPayments;

  const ProfileActionButtons({
    super.key,
    this.onEditProfile,
    this.onPayments,
  });

  @override
  Widget build(BuildContext context) {
    final buttonHeight = ResponsiveLayout.size(context, 48.0, min: 48.0);
    final radius = BorderRadius.circular(
      ResponsiveLayout.size(context, 12.0, min: 10.0),
    );
    final iconSize = ResponsiveLayout.size(context, 17.0, min: 16.0);
    final labelStyle = AppTypography.labelMdMedium
        .copyWith(
          fontFamily: AppTypography.fontFamilyPoppins,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        )
        .responsive(context);

    return Row(
      children: [
        // Left: Edit Profile
        Expanded(
          child: Material(
            color: Colors.white,
            borderRadius: radius,
            child: InkWell(
              onTap: onEditProfile,
              borderRadius: radius,
              child: Container(
                height: buttonHeight,
                padding: ResponsiveLayout.symmetric(context, horizontal: 10),
                decoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(
                    color: const Color(0xFF1E5BB0),
                    width: 1.4,
                  ),
                ),
                alignment: Alignment.center,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.edit_outlined,
                        size: iconSize,
                        color: const Color(0xFF1E5BB0),
                      ),
                      ResponsiveLayout.hGap(context, 6),
                      Text(
                        'Edit Profile',
                        maxLines: 1,
                        style: labelStyle.copyWith(
                          color: const Color(0xFF1E5BB0),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),

        ResponsiveLayout.hGap(context, 12),

        // Right: Payments
        Expanded(
          child: Material(
            color: const Color(0xFFFF6A00),
            borderRadius: radius,
            child: InkWell(
              onTap: onPayments,
              borderRadius: radius,
              child: Container(
                height: buttonHeight,
                padding: ResponsiveLayout.symmetric(context, horizontal: 10),
                decoration: BoxDecoration(
                  borderRadius: radius,
                ),
                alignment: Alignment.center,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.payments_outlined,
                        size: iconSize,
                        color: Colors.white,
                      ),
                      ResponsiveLayout.hGap(context, 6),
                      Text(
                        'Payments',
                        maxLines: 1,
                        style: labelStyle.copyWith(color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
