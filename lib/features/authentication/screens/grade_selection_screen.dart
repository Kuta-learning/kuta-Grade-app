import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/academic_stream.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/constants/grade_level.dart';
import '../../../core/router/route_names.dart';
import '../../../core/utils/responsive_layout.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../bloc/academic_selection/academic_selection_bloc.dart';
import '../bloc/auth_bloc.dart';

/// Screen allowing newly registered or onboarding students to select their grade level
/// and (for Grade 12) their academic specialization stream (Natural vs Social Science).
/// Integrates with [AcademicSelectionBloc] for dynamic step calculation and state persistence.
class GradeSelectionScreen extends StatelessWidget {
  final int initialStep;
  const GradeSelectionScreen({super.key, this.initialStep = 1});

  @override
  Widget build(BuildContext context) {
    // Check if AcademicSelectionBloc is already provided (e.g. in tests)
    AcademicSelectionBloc? existingBloc;
    try {
      existingBloc = context.read<AcademicSelectionBloc>();
    } catch (_) {}

    if (existingBloc != null) {
      if (initialStep == 2 && existingBloc.state.currentStep != 2) {
        existingBloc.add(const ChangeStep(2));
      }
      return const _GradeSelectionView();
    }

    AuthBloc? authBloc;
    try {
      authBloc = context.read<AuthBloc>();
    } catch (_) {}

    if (authBloc == null) {
      return const _GradeSelectionView();
    }

    // Provide AcademicSelectionBloc wired to AuthBloc's shared service
    return BlocProvider(
      create: (_) => AcademicSelectionBloc(
        authService: authBloc!.authService,
        authBloc: authBloc,
        initialStep: initialStep,
      ),
      child: const _GradeSelectionView(),
    );
  }
}

class _GradeSelectionView extends StatelessWidget {
  const _GradeSelectionView();

  void _onCtaPressed(BuildContext context, AcademicSelectionState state) {
    if (state.status == AcademicSelectionStatus.submitting) return;
    if (state.currentStep == 1 && state.isGrade12) {
      // Advance to Step 2 for Grade 12 Stream Selection
      context.read<AcademicSelectionBloc>().add(const ChangeStep(2));
    } else {
      // Complete academic selection
      context.read<AcademicSelectionBloc>().add(
        const SubmitAcademicSelection(),
      );
    }
  }

  void _onBackPressed(BuildContext context) {
    context.read<AcademicSelectionBloc>().add(const ChangeStep(1));
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AcademicSelectionBloc, AcademicSelectionState>(
      listener: (context, state) async {
        if (state.status == AcademicSelectionStatus.success) {
          // Flow: Registration -> Onboarding (Grade & Stream Selection) -> Login
          final email = state.updatedUser?.email ?? '';

          AuthBloc? authBloc;
          try {
            authBloc = context.read<AuthBloc>();
          } catch (_) {}

          final bloc = authBloc;
          if (bloc != null) {
            // Clear temporary onboarding session so student logs in fresh
            await bloc.authService.logout();
            bloc.add(const LogoutRequested());
          }

          if (!context.mounted) return;
          AppSnackBar.showSuccess(
            context,
            'Account setup completed! Please log in with your credentials.',
            title: 'Welcome to Kuta',
          );
          final loginUri = email.isNotEmpty
              ? '${RouteNames.login}?registered=true&email=${Uri.encodeComponent(email)}'
              : '${RouteNames.login}?registered=true';
          context.go(loginUri);
        } else if (state.status == AcademicSelectionStatus.failure &&
            state.errorMessage != null) {
          AppSnackBar.showError(context, state.errorMessage!);
        }
      },
      builder: (context, state) {
        final isSubmitting = state.status == AcademicSelectionStatus.submitting;

        return Scaffold(
          backgroundColor: AppColors.surfaceApp,
          body: SafeArea(
            child: Column(
              children: [
                // ==========================================
                // 1. TOP PROGRESSION HEADER
                // ==========================================
                _buildProgressHeader(context, state),

                // ==========================================
                // 2. SCROLLABLE STEP CONTENT
                // ==========================================
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: ResponsiveLayout.symmetric(
                      context,
                      horizontal: AppSpacing.space6,
                      vertical: AppSpacing.space4,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          // Keep grade cards well-proportioned on tablets.
                          maxWidth: ResponsiveLayout.contentMaxWidth(
                            context,
                            phone: double.infinity,
                            tablet: 560.0,
                          ),
                        ),
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 300),
                          switchInCurve: Curves.easeInOutCubic,
                          switchOutCurve: Curves.easeInOutCubic,
                          child: state.currentStep == 1
                              ? _buildStep1GradeSelection(context, state)
                              : _buildStep2StreamSelection(context, state),
                        ),
                      ),
                    ),
                  ),
                ),

                // ==========================================
                // 3. BOTTOM CTA BUTTON
                // ==========================================
                _buildBottomCta(context, state, isSubmitting),
              ],
            ),
          ),
        );
      },
    );
  }

  // ── 1. Top Progress Header ────────────────────────────────────────────────
  Widget _buildProgressHeader(
    BuildContext context,
    AcademicSelectionState state,
  ) {
    final badgeSize = ResponsiveLayout.size(context, 22.0, min: 20.0);
    final backButtonSize = ResponsiveLayout.size(context, 32.0, min: 28.0);

    return Padding(
      padding: ResponsiveLayout.only(
        context,
        left: AppSpacing.space6,
        top: AppSpacing.space4,
        right: AppSpacing.space6,
        bottom: AppSpacing.space2,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: ResponsiveLayout.contentMaxWidth(
              context,
              phone: double.infinity,
              tablet: 560.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  // Back Button (only shown on Step 2)
                  if (state.currentStep == 2) ...[
                    Padding(
                      padding: ResponsiveLayout.only(context, right: 8.0),
                      child: GestureDetector(
                        onTap: () => _onBackPressed(context),
                        behavior: HitTestBehavior.opaque,
                        // The visual is 32 dp, but the tap target is kept at
                        // the accessible 44 dp minimum.
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: Center(
                            child: Container(
                              width: backButtonSize,
                              height: backButtonSize,
                              decoration: BoxDecoration(
                                color: AppColors.surfaceWhite,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: AppColors.borderVariant,
                                ),
                              ),
                              child: Icon(
                                Icons.arrow_back_rounded,
                                size: ResponsiveLayout.size(
                                  context,
                                  18.0,
                                  min: 16.0,
                                ),
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],

                  // Numbered Step Badge
                  Container(
                    width: badgeSize,
                    height: badgeSize,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.accentDark,
                    ),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${state.currentStep}',
                          style: AppTypography.labelMdSemiBold
                              .copyWith(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              )
                              .responsive(context),
                        ),
                      ),
                    ),
                  ),
                  ResponsiveLayout.hGap(context, 8.0),

                  // Step label on the left, progress percentage on the right.
                  // Both stay flexible so large text scales ellipsize instead
                  // of overflowing.
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            state.stepLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.captionBold
                                .copyWith(
                                  color: AppColors.accentDark,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.5,
                                )
                                .responsive(context),
                          ),
                        ),
                        ResponsiveLayout.hGap(context, 8.0),
                        Flexible(
                          child: Text(
                            state.progressPercentText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                            style: AppTypography.bodyMd
                                .copyWith(
                                  color: AppColors.textSecondary,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                )
                                .responsive(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              ResponsiveLayout.vGap(context, 10),

              // Linear Progress Track
              ClipRRect(
                borderRadius: BorderRadius.circular(4.0),
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(
                    begin: 0.0,
                    end: state.progressPercentage,
                  ),
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.easeInOutCubic,
                  builder: (context, value, _) {
                    return LinearProgressIndicator(
                      value: value,
                      minHeight: ResponsiveLayout.size(context, 6.0, min: 5.0),
                      backgroundColor: AppColors.borderVariant,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        AppColors.orange500,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── 2. Step 1: Grade Selection ────────────────────────────────────────────
  Widget _buildStep1GradeSelection(
    BuildContext context,
    AcademicSelectionState state,
  ) {
    final grades = [
      _GradeOptionData(
        grade: GradeLevel.grade6,
        title: 'Grade 6',
        icon: Icons.menu_book_rounded,
        iconBgColor: const Color(0xFFEFF6FF),
        iconColor: const Color(0xFF2563EB),
      ),
      _GradeOptionData(
        grade: GradeLevel.grade8,
        title: 'Grade 8',
        icon: Icons.school_rounded,
        iconBgColor: const Color(0xFFF0FDF4),
        iconColor: const Color(0xFF16A34A),
      ),
      _GradeOptionData(
        grade: GradeLevel.grade12,
        title: 'Grade 12',
        icon: Icons.military_tech_rounded,
        iconBgColor: AppColors.accentLight,
        iconColor: AppColors.accentHover,
      ),
    ];

    return Column(
      key: const ValueKey('step_1'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResponsiveLayout.vGap(context, 16),

        // Title
        Text(
          'Which grade are you in?',
          textAlign: TextAlign.center,
          style: AppTypography.displayLg
              .copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
                letterSpacing: -0.5,
              )
              .responsive(context),
        ),
        ResponsiveLayout.vGap(context, 8),

        // Subtitle
        Padding(
          padding: ResponsiveLayout.symmetric(context, horizontal: 16.0),
          child: Text(
            'Select your current level to personalize your learning path.',
            textAlign: TextAlign.center,
            style: AppTypography.bodyLg
                .copyWith(
                  color: AppColors.authBrown.withValues(alpha: 0.8),
                  height: 1.4,
                )
                .responsive(context),
          ),
        ),

        ResponsiveLayout.vGap(context, 32),

        // Grade Option Cards
        ...grades.map((data) {
          final isSelected = state.selectedGrade == data.grade;

          return Padding(
            padding: ResponsiveLayout.only(context, bottom: 14.0),
            child: _buildGradeCard(
              context: context,
              data: data,
              isSelected: isSelected,
              onTap: () {
                context.read<AcademicSelectionBloc>().add(
                  SelectGrade(data.grade),
                );
              },
            ),
          );
        }),
      ],
    );
  }

  Widget _buildGradeCard({
    required BuildContext context,
    required _GradeOptionData data,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final iconBoxSize = ResponsiveLayout.size(context, 48.0, min: 42.0);
    final radioSize = ResponsiveLayout.size(context, 24.0, min: 22.0);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16.0),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeInOut,
          padding: ResponsiveLayout.symmetric(
            context,
            horizontal: 16.0,
            vertical: 16.0,
          ),
          decoration: BoxDecoration(
            color: AppColors.surfaceWhite,
            borderRadius: BorderRadius.circular(16.0),
            border: Border.all(
              color: isSelected ? AppColors.orange500 : AppColors.borderVariant,
              width: isSelected ? 2.0 : 1.0,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: AppColors.orange500.withValues(alpha: 0.15),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : AppElevation.elevation1,
          ),
          child: Row(
            children: [
              // Grade Leading Icon
              Container(
                width: iconBoxSize,
                height: iconBoxSize,
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.orange500 : data.iconBgColor,
                  borderRadius: BorderRadius.circular(12.0),
                ),
                child: Icon(
                  data.icon,
                  color: isSelected ? Colors.white : data.iconColor,
                  size: ResponsiveLayout.size(context, 24.0, min: 20.0),
                ),
              ),
              ResponsiveLayout.hGap(context, 16.0),

              // Title — flexible so large text scales wrap instead of
              // pushing the radio indicator out of the card.
              Expanded(
                child: Text(
                  data.title,
                  style: AppTypography.headlineLg
                      .copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                        fontSize: 18,
                      )
                      .responsive(context),
                ),
              ),

              // Radio / Check Circle
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: radioSize,
                height: radioSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isSelected ? AppColors.accentDark : Colors.transparent,
                  border: Border.all(
                    color: isSelected
                        ? AppColors.accentDark
                        : const Color(0xFFCBD5E1),
                    width: 2.0,
                  ),
                ),
                child: isSelected
                    ? Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: ResponsiveLayout.size(
                          context,
                          16.0,
                          min: 14.0,
                        ),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── 3. Step 2: Stream Selection (Grade 12) ────────────────────────────────
  Widget _buildStep2StreamSelection(
    BuildContext context,
    AcademicSelectionState state,
  ) {
    return Column(
      key: const ValueKey('step_2'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResponsiveLayout.vGap(context, 16),

        // Title
        Text(
          'Select your stream',
          textAlign: TextAlign.center,
          style: AppTypography.displayLg
              .copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
                letterSpacing: -0.5,
              )
              .responsive(context),
        ),
        ResponsiveLayout.vGap(context, 6),

        // Subtitle
        Text(
          'Grade 12 academic track',
          textAlign: TextAlign.center,
          style: AppTypography.bodyLg
              .copyWith(color: AppColors.textSecondary)
              .responsive(context),
        ),

        ResponsiveLayout.vGap(context, 28),

        // Natural Science Card
        _buildStreamCard(
          context: context,
          stream: AcademicStream.natural,
          icon: Icons.science_rounded,
          iconBgColor: const Color(0xFFFFEDD5),
          iconColor: const Color(0xFFC2410C),
          isSelected: state.selectedStream == AcademicStream.natural,
          onTap: () {
            context.read<AcademicSelectionBloc>().add(
              const SelectStream(AcademicStream.natural),
            );
          },
        ),

        ResponsiveLayout.vGap(context, 16),

        // Social Science Card
        _buildStreamCard(
          context: context,
          stream: AcademicStream.social,
          icon: Icons.account_balance_rounded,
          iconBgColor: const Color(0xFFE0E7FF),
          iconColor: const Color(0xFF4338CA),
          isSelected: state.selectedStream == AcademicStream.social,
          onTap: () {
            context.read<AcademicSelectionBloc>().add(
              const SelectStream(AcademicStream.social),
            );
          },
        ),
      ],
    );
  }

  Widget _buildStreamCard({
    required BuildContext context,
    required AcademicStream stream,
    required IconData icon,
    required Color iconBgColor,
    required Color iconColor,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final iconAvatarSize = ResponsiveLayout.size(context, 44.0, min: 38.0);
    final radioSize = ResponsiveLayout.size(context, 24.0, min: 22.0);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18.0),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeInOut,
          padding: ResponsiveLayout.all(context, 18.0),
          decoration: BoxDecoration(
            color: AppColors.surfaceWhite,
            borderRadius: BorderRadius.circular(18.0),
            border: Border.all(
              color: isSelected ? AppColors.orange500 : AppColors.borderVariant,
              width: isSelected ? 2.0 : 1.0,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: AppColors.orange500.withValues(alpha: 0.15),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : AppElevation.elevation1,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Row: Avatar Icon + Title/Subtitle + Radio
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Icon Avatar
                  Container(
                    width: iconAvatarSize,
                    height: iconAvatarSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isSelected ? AppColors.orange500 : iconBgColor,
                    ),
                    child: Icon(
                      icon,
                      color: isSelected ? Colors.white : iconColor,
                      size: ResponsiveLayout.size(context, 22.0, min: 19.0),
                    ),
                  ),
                  ResponsiveLayout.hGap(context, 14.0),

                  // Title & Career Subtitle
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          stream.displayName,
                          style: AppTypography.headlineLg
                              .copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                                fontSize: 17.5,
                              )
                              .responsive(context),
                        ),
                        ResponsiveLayout.vGap(context, 3),
                        Text(
                          stream.description,
                          style: AppTypography.bodyMd
                              .copyWith(
                                color: AppColors.textSecondary,
                                fontSize: 12.5,
                                height: 1.35,
                              )
                              .responsive(context),
                        ),
                      ],
                    ),
                  ),

                  ResponsiveLayout.hGap(context, 8.0),

                  // Radio Check Indicator
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: radioSize,
                    height: radioSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isSelected
                          ? AppColors.accentDark
                          : Colors.transparent,
                      border: Border.all(
                        color: isSelected
                            ? AppColors.accentDark
                            : const Color(0xFFCBD5E1),
                        width: 2.0,
                      ),
                    ),
                    child: isSelected
                        ? Icon(
                            Icons.check_rounded,
                            color: Colors.white,
                            size: ResponsiveLayout.size(
                              context,
                              16.0,
                              min: 14.0,
                            ),
                          )
                        : null,
                  ),
                ],
              ),

              ResponsiveLayout.vGap(context, 14),

              // Subject Pills
              Wrap(
                spacing: ResponsiveLayout.size(context, 6.0),
                runSpacing: ResponsiveLayout.size(context, 6.0),
                children: stream.subjects.map((subject) {
                  return Container(
                    padding: ResponsiveLayout.symmetric(
                      context,
                      horizontal: 10.0,
                      vertical: 5.0,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.containerHigh,
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    child: Text(
                      subject,
                      style: AppTypography.labelSm
                          .copyWith(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF334155),
                          )
                          .responsive(context),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── 4. Bottom CTA Button ──────────────────────────────────────────────────
  Widget _buildBottomCta(
    BuildContext context,
    AcademicSelectionState state,
    bool isSubmitting,
  ) {
    final canProceed = state.canProceed && !isSubmitting;
    final buttonHeight = ResponsiveLayout.size(context, 54.0, min: 50.0);

    return Padding(
      padding: ResponsiveLayout.only(
        context,
        left: AppSpacing.space6,
        top: AppSpacing.space2,
        right: AppSpacing.space6,
        bottom: AppSpacing.space6,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: ResponsiveLayout.contentMaxWidth(
              context,
              phone: double.infinity,
              tablet: 560.0,
            ),
          ),
          child: SizedBox(
            width: double.infinity,
            height: buttonHeight,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color:
                    canProceed ? AppColors.orange500 : AppColors.borderVariant,
                borderRadius: BorderRadius.circular(9999),
                boxShadow: canProceed
                    ? [
                        BoxShadow(
                          color: AppColors.orange500.withValues(alpha: 0.35),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ]
                    : null,
              ),
              child: ElevatedButton(
                onPressed: canProceed
                    ? () => _onCtaPressed(context, state)
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9999),
                  ),
                ),
                child: isSubmitting
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              state.ctaLabel,
                              style: AppTypography.headlineLg
                                  .copyWith(
                                    color: Colors.white,
                                    fontSize: 16.5,
                                    letterSpacing: 0.2,
                                  )
                                  .responsive(context),
                            ),
                            ResponsiveLayout.hGap(context, 8.0),
                            Icon(
                              Icons.arrow_forward_rounded,
                              color: Colors.white,
                              size: ResponsiveLayout.size(
                                context,
                                20.0,
                                min: 18.0,
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GradeOptionData {
  final GradeLevel grade;
  final String title;
  final IconData icon;
  final Color iconBgColor;
  final Color iconColor;

  _GradeOptionData({
    required this.grade,
    required this.title,
    required this.icon,
    required this.iconBgColor,
    required this.iconColor,
  });
}
