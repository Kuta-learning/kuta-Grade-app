import 'package:flutter/material.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/utils/responsive_layout.dart';

/// Primary profile action button: Edit Profile (outlined blue).
/// Payments now lives in its own dedicated bottom-navigation tab.
class ProfileActionButtons extends StatelessWidget {
  final VoidCallback? onEditProfile;

  const ProfileActionButtons({
    super.key,
    this.onEditProfile,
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

    return Material(
      color: Colors.white,
      borderRadius: radius,
      child: InkWell(
        onTap: onEditProfile,
        borderRadius: radius,
        child: Container(
          height: buttonHeight,
          width: double.infinity,
          padding: ResponsiveLayout.symmetric(context, horizontal: 14),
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
    );
  }
}
