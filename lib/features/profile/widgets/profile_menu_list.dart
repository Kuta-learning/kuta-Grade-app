import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';

/// Expandable support & settings menu list on the Profile screen.
///
/// Three white accordion rows:
/// 1. Payment Methods (structured Chapa gateway overview)
/// 2. Help Center (FAQs & support details)
/// 3. Privacy Policy (data handling & student privacy summary)
class ProfileMenuList extends StatefulWidget {
  const ProfileMenuList({super.key});

  @override
  State<ProfileMenuList> createState() => _ProfileMenuListState();
}

class _ProfileMenuListState extends State<ProfileMenuList> {
  int? _expandedIndex;

  static const List<({IconData icon, String title})> _items = [
    (icon: Icons.payments_outlined, title: 'Payment Methods'),
    (icon: Icons.help_outline_rounded, title: 'Help Center'),
    (icon: Icons.shield_outlined, title: 'Privacy Policy'),
  ];

  void _toggle(int index) {
    setState(() {
      _expandedIndex = _expandedIndex == index ? null : index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFE5E7EB),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          for (var i = 0; i < _items.length; i++) ...[
            if (i > 0)
              const Divider(
                height: 1,
                thickness: 1,
                color: Color(0xFFF1F5F9),
              ),
            _ExpandableMenuTile(
              icon: _items[i].icon,
              title: _items[i].title,
              isFirst: i == 0,
              isLast: i == _items.length - 1,
              isExpanded: _expandedIndex == i,
              onTap: () => _toggle(i),
              expandedChild: _buildDropdownContent(i),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDropdownContent(int index) {
    switch (index) {
      case 0:
        return const _PaymentMethodsDropdown();
      case 1:
        return const _HelpCenterDropdown();
      case 2:
      default:
        return const _PrivacyPolicyDropdown();
    }
  }
}

class _ExpandableMenuTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final bool isFirst;
  final bool isLast;
  final bool isExpanded;
  final VoidCallback onTap;
  final Widget expandedChild;

  const _ExpandableMenuTile({
    required this.icon,
    required this.title,
    required this.isFirst,
    required this.isLast,
    required this.isExpanded,
    required this.onTap,
    required this.expandedChild,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.vertical(
      top: isFirst ? const Radius.circular(16) : Radius.zero,
      bottom: isLast ? const Radius.circular(16) : Radius.zero,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: Colors.white,
          borderRadius: isExpanded && isLast
              ? const BorderRadius.vertical(top: Radius.zero)
              : radius,
          child: InkWell(
            borderRadius: isExpanded && isLast ? BorderRadius.zero : radius,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
              child: Row(
                children: [
                  Icon(
                    icon,
                    size: 22,
                    color: AppColors.brandPrimary,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      title,
                      style: AppTypography.bodyMdMedium.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  AnimatedRotation(
                    turns: isExpanded ? 0.25 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: const Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedCrossFade(
          firstChild: const SizedBox(width: double.infinity, height: 0),
          secondChild: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: isLast
                  ? const BorderRadius.vertical(bottom: Radius.circular(16))
                  : BorderRadius.zero,
              border: const Border(
                top: BorderSide(color: Color(0xFFF1F5F9), width: 1),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: expandedChild,
          ),
          crossFadeState: isExpanded
              ? CrossFadeState.showSecond
              : CrossFadeState.showFirst,
          duration: const Duration(milliseconds: 200),
        ),
      ],
    );
  }
}

class _PaymentMethodsDropdown extends StatelessWidget {
  const _PaymentMethodsDropdown();

  static const List<({IconData icon, String label})> _channels = [
    (icon: Icons.phone_android_rounded, label: 'Telebirr'),
    (icon: Icons.account_balance_wallet_outlined, label: 'CBE Birr'),
    (icon: Icons.account_balance_outlined, label: 'Bank Transfer'),
    (icon: Icons.credit_card_outlined, label: 'Debit / Credit Card'),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: const Color(0xFFDCFCE7),
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.verified_user_outlined,
                color: Color(0xFF15803D),
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Chapa Payment',
                style: AppTypography.labelMd.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFDCFCE7),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'ACTIVE GATEWAY',
                style: AppTypography.labelSm.copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF15803D),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'All individual exam, year, subject, and short-notes payments are processed through Chapa.',
          style: AppTypography.labelMdMedium.copyWith(
            color: AppColors.textSecondary,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Supported Channels',
          style: AppTypography.labelSm.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _channels.map((channel) {
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    channel.icon,
                    size: 15,
                    color: AppColors.brandPrimary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    channel.label,
                    style: AppTypography.labelSm.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _HelpCenterDropdown extends StatelessWidget {
  const _HelpCenterDropdown();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: const [
        _InfoBullet(
          title: 'Unlocking Exams & Short Notes',
          body:
              'Tap the Payments button on your Profile to select specific exams, full subjects, exam years, or Short Notes packages.',
        ),
        SizedBox(height: 10),
        _InfoBullet(
          title: 'School Activation Codes',
          body:
              'If your school provided a key (e.g., KUTA-XXXX-XXXX), enter it in the School Activation Code card on your Profile to unlock your bundle.',
        ),
        SizedBox(height: 10),
        _InfoBullet(
          title: 'Need Assistance?',
          body:
              'Contact our student support team at support@kutalearning.com (Mon–Sat, 8:30 AM – 6:00 PM EAT) with your registered email.',
        ),
      ],
    );
  }
}

class _PrivacyPolicyDropdown extends StatelessWidget {
  const _PrivacyPolicyDropdown();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: const [
        _InfoBullet(
          title: 'Information We Collect',
          body:
              'We collect your name, email address, grade level, academic stream, and learning progress (exam attempts, scores, and bookmarks).',
        ),
        SizedBox(height: 10),
        _InfoBullet(
          title: 'How Your Data Is Used',
          body:
              'Your profile and study history are used strictly to personalize grade-appropriate papers, sync bookmarks, and unlock purchased bundles.',
        ),
        SizedBox(height: 10),
        _InfoBullet(
          title: 'Data Security & Control',
          body:
              'All API traffic and tokens are protected, and we never sell student data to third parties. You can update your profile details anytime from Edit Profile.',
        ),
      ],
    );
  }
}

class _InfoBullet extends StatelessWidget {
  final String title;
  final String body;

  const _InfoBullet({required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: AppTypography.labelMdSemiBold.copyWith(
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          body,
          style: AppTypography.labelMdMedium.copyWith(
            color: AppColors.textSecondary,
            height: 1.45,
          ),
        ),
      ],
    );
  }
}
