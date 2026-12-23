import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/utils/responsive_layout.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/asset_constants.dart';
import '../../../core/router/route_names.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../../../core/widgets/dot_lottie_loading_widget.dart';
import '../../authentication/bloc/auth_bloc.dart';
import '../../grades/widgets/grade_screen_shell.dart';
import '../bloc/profile_bloc.dart';
import '../models/profile_model.dart';
import '../widgets/profile_action_buttons.dart';
import '../widgets/profile_activation_code_card.dart';
import '../widgets/profile_header_card.dart';
import '../widgets/profile_logout_button.dart';
import '../widgets/profile_menu_list.dart';
import '../../payments/services/payment_service.dart';

/// Student Profile screen:
/// Header, Edit Profile & Payments buttons, School Activation Code entry,
/// expandable support menu (Payment Methods with Chapa, Help Center, Privacy Policy),
/// and logout.
class ProfileScreen extends StatefulWidget {
  final bool showBottomNav;
  final PaymentService? paymentService;

  const ProfileScreen({
    super.key,
    this.showBottomNav = false,
    this.paymentService,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    // Load profile data on entry
    context.read<ProfileBloc>().add(const ProfileLoadRequested());
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthBloc, AuthState>(
      listener: (context, state) {
        if (state is AuthUnauthenticated && !state.sessionExpired) {
          context.read<ProfileBloc>().add(const ProfileResetRequested());
          AppSnackBar.showSuccess(
            context,
            'You have been logged out successfully.',
            title: 'Goodbye',
          );
          context.go(RouteNames.login);
        }
      },
      child: BlocBuilder<ProfileBloc, ProfileState>(
        builder: (context, state) {
          final (profile, isLoading, errorMessage) = _resolve(state);

          return Scaffold(
            extendBody: true,
            backgroundColor: const Color(0xFFF8F9FA),
            appBar: _ProfileAppBar(
              onNotificationsPressed: () => AppSnackBar.showInfo(
                context,
                'No new notifications right now.',
                title: 'Notifications',
              ),
            ),
            body: SafeArea(
              top: false,
              bottom: false,
              child: _buildBody(context, profile, isLoading, errorMessage),
            ),
            bottomNavigationBar: widget.showBottomNav
                ? const GradeBottomNavBar(currentIndex: 3)
                : null,
          );
        },
      ),
    );
  }

  (ProfileModel?, bool, String?) _resolve(ProfileState state) {
    return switch (state) {
      ProfileLoaded(:final profile) => (profile, false, null),
      ProfileLoading(:final previous) => (previous, previous == null, null),
      ProfileError(:final message, :final lastProfile) => (
        lastProfile,
        false,
        message,
      ),
      ProfileInitial() => (null, true, null),
    };
  }

  Widget _buildBody(
    BuildContext context,
    ProfileModel? profile,
    bool isLoading,
    String? errorMessage,
  ) {
    // Full-screen loading
    if (profile == null && isLoading) {
      return Center(
        child: Transform.translate(
          offset: const Offset(0, -75),
          child: const DotLottieLoadingWidget(
            assetPath: AssetConstants.loadingAnimation1,
            color: AppColors.orange500,
            size: 200,
          ),
        ),
      );
    }

    // Full-screen error with retry when nothing is loaded yet
    if (profile == null && errorMessage != null) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final verticalPadding = ResponsiveLayout.size(context, 24.0);
          final minHeight = constraints.maxHeight - verticalPadding * 2;
          return SingleChildScrollView(
            padding: ResponsiveLayout.all(context, 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: minHeight > 0 ? minHeight : 0.0,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Something went wrong',
                        textAlign: TextAlign.center,
                        style: AppTypography.subtitleLg
                            .copyWith(
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            )
                            .responsive(context),
                      ),
                      ResponsiveLayout.vGap(context, 8),
                      Text(
                        errorMessage,
                        style: AppTypography.bodyMd
                            .copyWith(color: AppColors.textSecondary)
                            .responsive(context),
                        textAlign: TextAlign.center,
                      ),
                      ResponsiveLayout.vGap(context, 20),
                      ElevatedButton.icon(
                        onPressed: () => context.read<ProfileBloc>().add(
                          const ProfileLoadRequested(),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0F4C97),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 48),
                          padding: ResponsiveLayout.symmetric(
                            context,
                            horizontal: 18,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              ResponsiveLayout.size(context, 10.0, min: 8.0),
                            ),
                          ),
                        ),
                        icon: Icon(
                          Icons.refresh,
                          size: ResponsiveLayout.size(context, 18.0, min: 16.0),
                        ),
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Try again',
                            maxLines: 1,
                            style: AppTypography.labelMd
                                .copyWith(
                                  fontFamily: AppTypography.fontFamilyPoppins,
                                  fontWeight: FontWeight.w600,
                                )
                                .responsive(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
    }

    // Loaded content matching Screenshot 1 layout
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: ClampingScrollPhysics(),
      ),
      padding: ResponsiveLayout.only(
        context,
        left: 16,
        top: 16,
        right: 16,
        bottom: 108,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: ResponsiveLayout.isTablet(context)
                ? 560.0
                : double.infinity,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ProfileHeaderCard(
                profile: profile,
                onEditTapped: () => _openEditProfile(context),
              ),
              ResponsiveLayout.vGap(context, 12),
              ProfileActionButtons(
                onEditProfile: () => _openEditProfile(context),
                onPayments: () => _openPayments(context),
              ),
              ResponsiveLayout.vGap(context, 12),
              ProfileActivationCodeCard(paymentService: widget.paymentService),
              ResponsiveLayout.vGap(context, 12),
              const ProfileMenuList(),
              ResponsiveLayout.vGap(context, 14),
              const ProfileLogoutButton(),
            ],
          ),
        ),
      ),
    );
  }

  void _openEditProfile(BuildContext context) {
    context.push(RouteNames.editProfile);
  }

  void _openPayments(BuildContext context) {
    context.push(RouteNames.payments);
  }
}

/// Navy/Royal blue app bar matching Screenshot 1:
/// "Kuta Learning" title and notification bell (no back arrow on this main tab screen).
class _ProfileAppBar extends StatelessWidget implements PreferredSizeWidget {
  final VoidCallback? onNotificationsPressed;

  const _ProfileAppBar({this.onNotificationsPressed});

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: const Color(0xFF0F4C97), // Brand Primary Royal Blue
      elevation: 0,
      centerTitle: false,
      automaticallyImplyLeading: false,
      title: Text(
        'Kuta Learning',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.headlineMd
            .copyWith(
              fontWeight: FontWeight.w700,
              color: Colors.white,
              letterSpacing: -0.2,
            )
            .responsive(context),
      ),
      actions: [
        IconButton(
          icon: Icon(
            Icons.notifications_none_rounded,
            color: Colors.white,
            size: ResponsiveLayout.size(context, 24.0, min: 22.0),
          ),
          tooltip: 'Notifications',
          onPressed: onNotificationsPressed,
        ),
        ResponsiveLayout.hGap(context, 4),
      ],
    );
  }
}
