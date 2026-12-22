import 'package:flutter/material.dart';

import '../../../core/constants/app_typography.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/utils/responsive_layout.dart';
import '../models/profile_model.dart';

/// Circular avatar with the orange brand ring, soft peach glow, and a
/// bottom-right pencil edit badge — matching the Figma profile header.
/// The edit badge is visual-only this phase (avatar editing comes later).
class ProfileAvatar extends StatelessWidget {
  final ProfileModel? profile;
  final double size;
  final VoidCallback? onEditTapped;
  final bool showEditBadge;

  const ProfileAvatar({
    super.key,
    this.profile,
    this.size = 96,
    this.onEditTapped,
    this.showEditBadge = true,
  });

  String get _initials {
    final name = profile?.fullName ?? '';
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    if (parts.isEmpty) return '';
    final buffer = StringBuffer(parts.first[0].toUpperCase());
    if (parts.length > 1) {
      buffer.write(parts.last[0].toUpperCase());
    }
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    final badgeSize = ResponsiveLayout.size(context, 30.0, min: 26.0);
    final ringWidth = ResponsiveLayout.size(context, 3.5, min: 3.0);
    final resolvedAvatar = ApiEndpoints.resolveMediaUrl(profile?.avatarUrl);
    final effectiveImageUrl = resolvedAvatar ??
        'https://images.unsplash.com/photo-1539571696357-5a69c17a67c6?w=300&auto=format&fit=crop';

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Ring + soft peach glow + avatar image
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: const Color(0xFFFF6A00),
                width: ringWidth,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFF6A00).withValues(alpha: 0.22),
                  spreadRadius: 3,
                  blurRadius: 0,
                ),
              ],
            ),
            child: ClipOval(
              child: Image.network(
                effectiveImageUrl,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) =>
                    _buildFallback(context),
              ),
            ),
          ),
          // Pencil edit badge (bottom-right)
          if (showEditBadge)
            Positioned(
              right: 0,
              bottom: 0,
              child: GestureDetector(
                onTap: onEditTapped,
                child: Container(
                  width: badgeSize,
                  height: badgeSize,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF5A2508), // Dark chocolate/bronze from screenshot
                    border: Border.all(
                      color: Colors.white,
                      width: 2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.edit,
                    size: ResponsiveLayout.size(context, 14.0, min: 12.0),
                    color: Colors.white,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFallback(BuildContext context) {
    final initials = _initials;
    if (initials.isEmpty) {
      return Container(
        color: const Color(0xFFE2E8F0),
        child: Icon(
          Icons.person,
          size: ResponsiveLayout.size(context, 48.0, min: 36.0),
          color: const Color(0xFF0F4C97),
        ),
      );
    }
    return Container(
      color: const Color(0xFFE2E8F0),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(8),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          initials,
          style: AppTypography.titleMdDesktop
              .copyWith(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0F4C97),
              )
              .responsive(context),
        ),
      ),
    );
  }
}
