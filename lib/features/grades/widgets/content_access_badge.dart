import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/route_names.dart';
import '../models/content_access.dart';

/// Small, reusable label for the access state supplied by the backend.
class ContentAccessBadge extends StatelessWidget {
  final ContentAccess access;
  final bool compact;

  const ContentAccessBadge({
    super.key,
    required this.access,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final (background, foreground, icon) = switch (access.state) {
      ContentAccessState.free => (
        const Color(0xFFE8F5E9),
        const Color(0xFF2E7D32),
        Icons.check_circle_outline_rounded,
      ),
      ContentAccessState.preview => (
        const Color(0xFFEFF6FF),
        const Color(0xFF2563EB),
        Icons.visibility_outlined,
      ),
      ContentAccessState.locked => (
        const Color(0xFFFFF7ED),
        const Color(0xFFC2410C),
        Icons.lock_outline_rounded,
      ),
      ContentAccessState.purchased => (
        const Color(0xFFE8F5E9),
        const Color(0xFF2E7D32),
        Icons.verified_outlined,
      ),
    };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 9,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: compact ? 12 : 13, color: foreground),
          const SizedBox(width: 4),
          Text(
            access.label,
            style: TextStyle(
              fontFamily: AppTypography.fontFamilyOpenSans,
              fontSize: compact ? 10 : 11,
              fontWeight: FontWeight.w700,
              color: foreground,
            ),
          ),
        ],
      ),
    );
  }
}

/// Prompts the student to unlock paid content and hands off to the Payments
/// screen (`RouteNames.payments`) using the standardized dialog styling.
Future<void> showPurchasePrompt(
  BuildContext context, {
  required String contentTitle,
  required ContentAccess access,
}) {
  final price = access.price == null
      ? null
      : '${access.currency.isEmpty ? '' : '${access.currency} '}${access.price}';

  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.orange500.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.lock_outline_rounded,
              color: AppColors.orange500,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Unlock Content',
              style: TextStyle(
                fontFamily: AppTypography.fontFamilyPoppins,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.headlineDark,
              ),
            ),
          ),
        ],
      ),
      content: Text(
        price == null
            ? '$contentTitle requires a purchase or school activation code to access the full content.'
            : '$contentTitle requires a purchase or school activation code to access the full content.\n\nPrice: $price',
        style: const TextStyle(
          fontFamily: AppTypography.fontFamilyOpenSans,
          fontSize: 14,
          height: 1.5,
          color: AppColors.textSecondary,
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          style: OutlinedButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF1E5BB0),
            side: const BorderSide(color: Color(0xFF1E5BB0), width: 1.4),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text(
            'Close',
            style: TextStyle(
              fontFamily: AppTypography.fontFamilyOpenSans,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        ElevatedButton.icon(
          onPressed: () {
            Navigator.of(dialogContext).pop();
            context.push(RouteNames.payments);
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.orange500,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          icon: const Icon(Icons.shopping_bag_outlined, size: 17),
          label: const Text(
            'View Payments',
            style: TextStyle(
              fontFamily: AppTypography.fontFamilyOpenSans,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}
