import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/utils/responsive_layout.dart';

import '../../authentication/bloc/auth_bloc.dart';

/// Red outlined logout button matching Screenshot 1 reference design.
class ProfileLogoutButton extends StatelessWidget {
  const ProfileLogoutButton({super.key});

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(
      ResponsiveLayout.size(context, 12.0, min: 10.0),
    );
    final buttonHeight = ResponsiveLayout.size(context, 48.0, min: 48.0);

    return Material(
      color: Colors.white,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: () => context.read<AuthBloc>().add(const LogoutRequested()),
        child: Container(
          height: buttonHeight,
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: const Color(0xFFDC2626).withValues(alpha: 0.7),
              width: 1.2,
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
                  Icons.logout_rounded,
                  color: const Color(0xFFDC2626),
                  size: ResponsiveLayout.size(context, 20.0, min: 18.0),
                ),
                ResponsiveLayout.hGap(context, 8),
                Text(
                  'Logout',
                  style: AppTypography.bodyMd
                      .copyWith(
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFFDC2626),
                      )
                      .responsive(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
