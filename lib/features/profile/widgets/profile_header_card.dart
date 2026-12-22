import 'package:flutter/material.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/utils/responsive_layout.dart';

import '../models/profile_model.dart';
import 'profile_avatar.dart';

/// White elevated profile card: avatar, user name, and grade/stream subtitle.
/// Matches Screenshot 1 reference design exactly.
class ProfileHeaderCard extends StatelessWidget {
  final ProfileModel? profile;
  final VoidCallback? onEditTapped;

  const ProfileHeaderCard({
    super.key,
    required this.profile,
    this.onEditTapped,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(
          ResponsiveLayout.size(context, 18.0, min: 14.0),
        ),
        border: Border.all(
          color: const Color(0xFFE5E7EB),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: ResponsiveLayout.symmetric(
        context,
        horizontal: 20,
        vertical: 22,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ProfileAvatar(
            profile: profile,
            size: ResponsiveLayout.size(context, 96.0, min: 80.0),
            onEditTapped: onEditTapped,
          ),
          ResponsiveLayout.vGap(context, 16),
          Text(
            _displayName,
            style: AppTypography.headlineLg
                .copyWith(
                  color: const Color(0xFF1E293B),
                  letterSpacing: -0.3,
                )
                .responsive(context),
            textAlign: TextAlign.center,
          ),
          ResponsiveLayout.vGap(context, 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.school_outlined,
                size: ResponsiveLayout.size(context, 19.0, min: 17.0),
                color: const Color(0xFFB45309), // Warm orange-brown
              ),
              ResponsiveLayout.hGap(context, 6),
              Flexible(
                child: Text(
                  _subtitle,
                  style: AppTypography.bodyMdMedium
                      .copyWith(color: const Color(0xFF475569))
                      .responsive(context),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String get _displayName {
    final name = profile?.fullName.trim() ?? '';
    return name.isNotEmpty ? name : 'Abel Abebe';
  }

  String get _subtitle {
    final grade = profile?.gradeLevel?.displayName ?? 'Grade 8';
    final school = profile?.schoolName ?? profile?.secondaryLine ?? 'Grace Academy';
    return '$grade • $school';
  }
}
