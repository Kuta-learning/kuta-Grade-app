import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';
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

/// Temporary purchase hand-off until the purchase endpoint/payment flow is
/// supplied by the backend team. Keeping it here gives all locked content a
/// consistent user experience without pretending a purchase succeeded.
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Row(
        children: [
          Icon(Icons.lock_outline_rounded, color: AppColors.orange500),
          SizedBox(width: 10),
          Expanded(child: Text('Unlock content')),
        ],
      ),
      content: Text(
        price == null
            ? '$contentTitle requires a purchase to access the full content.'
            : '$contentTitle requires a purchase to access the full content\n\nPrice: $price',
        style: const TextStyle(
          fontFamily: AppTypography.fontFamilyOpenSans,
          height: 1.45,
          color: AppColors.textSecondary,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Close'),
        ),
        FilledButton.icon(
          onPressed: () {
            Navigator.of(dialogContext).pop();
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Purchase options will appear when the payment service is connected.',
                ),
              ),
            );
          },
          icon: const Icon(Icons.shopping_bag_outlined, size: 17),
          label: const Text('Purchase'),
        ),
      ],
    ),
  );
}
