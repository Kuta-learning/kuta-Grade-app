import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/cache/cache_manager.dart';
import '../../../core/constants/academic_stream.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/constants/grade_level.dart';
import '../../../core/utils/responsive_layout.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../../authentication/bloc/auth_bloc.dart';
import '../../authentication/services/auth_service.dart';
import '../bloc/profile_bloc.dart';
import '../models/profile_model.dart';
import '../widgets/profile_avatar.dart';

enum _PasswordChangeStep { requestOtp, verifyOtp, setNewPassword }

const Color _outlineBlue = Color(0xFF1E5BB0);

/// Screen allowing the student to view read-only account metadata (`email`, `schoolName`),
/// edit their profile (`name`, `gradeLevel`, `stream`) via `PUT /auth/profile`,
/// and change their password via the 3-step auth OTP verification flow.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  static const List<GradeLevel> _supportedGrades = [
    GradeLevel.grade6,
    GradeLevel.grade8,
    GradeLevel.grade12,
  ];

  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();

  final _otpController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  GradeLevel? _selectedGrade;
  AcademicStream? _selectedStream;
  GradeLevel? _initialGrade;
  AcademicStream? _initialStream;
  ProfileModel? _baseProfile;
  bool _awaitingSave = false;

  bool _showPasswordSection = false;
  _PasswordChangeStep _passwordStep = _PasswordChangeStep.requestOtp;
  String? _resetToken;
  bool _isSendingOtp = false;
  bool _isVerifyingOtp = false;
  bool _isChangingPassword = false;
  bool _obscureNew = true;
  bool _obscureConfirm = true;

  @override
  void initState() {
    super.initState();
    _hydrateInitialProfile();
  }

  void _hydrateInitialProfile() {
    final profileState = context.read<ProfileBloc>().state;
    ProfileModel? current = switch (profileState) {
      ProfileLoaded(:final profile) => profile,
      ProfileLoading(:final previous) => previous,
      ProfileError(:final lastProfile) => lastProfile,
      ProfileInitial() => null,
    };

    if (current == null) {
      final authState = context.read<AuthBloc>().state;
      if (authState is AuthAuthenticated) {
        current = ProfileModel.fromUser(authState.user);
      }
    }

    if (current != null) {
      _baseProfile = current;
      _nameController.text = current.fullName;
      _selectedGrade = _supportedGrades.contains(current.gradeLevel)
          ? current.gradeLevel
          : null;
      _selectedStream = current.academicStream;
      _initialGrade = current.gradeLevel;
      _initialStream = current.academicStream;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _otpController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submitProfile() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (_selectedGrade == null) {
      AppSnackBar.showError(context, 'Please select your grade level.');
      return;
    }

    if (_selectedGrade == GradeLevel.grade12 && _selectedStream == null) {
      AppSnackBar.showError(
        context,
        'Please select your academic stream for Grade 12.',
      );
      return;
    }

    final isGrade12 = _selectedGrade == GradeLevel.grade12;
    final gradeOrStreamChanged = (_initialGrade != null &&
            _initialGrade != _selectedGrade) ||
        (_initialStream != null &&
            _initialStream != (isGrade12 ? _selectedStream : null));

    if (gradeOrStreamChanged) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) {
          final dialogRadius = BorderRadius.circular(
            ResponsiveLayout.size(ctx, 16.0, min: 12.0),
          );
          final buttonRadius = BorderRadius.circular(
            ResponsiveLayout.size(ctx, 10.0, min: 8.0),
          );
          final actionLabelStyle = AppTypography.labelMd
              .copyWith(
                fontFamily: AppTypography.fontFamilyPoppins,
                fontWeight: FontWeight.w600,
              )
              .responsive(ctx);
          return AlertDialog(
            scrollable: true,
            shape: RoundedRectangleBorder(borderRadius: dialogRadius),
            title: Text(
              'Change Grade or Stream?',
              style: AppTypography.titleMd
                  .copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  )
                  .responsive(ctx),
            ),
            content: Text(
              'Switching your grade or stream updates your subjects, exam papers, and short notes. '
              'Paid bundles or school access unlocked for your previous grade may not apply to the new grade.',
              style: AppTypography.bodyMd
                  .copyWith(
                    color: AppColors.textSecondary,
                    height: 1.45,
                  )
                  .responsive(ctx),
            ),
            actions: [
              OutlinedButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _outlineBlue,
                  minimumSize: const Size(0, 48),
                  padding: ResponsiveLayout.symmetric(
                    ctx,
                    horizontal: 14,
                    vertical: 10,
                  ),
                  side: const BorderSide(color: _outlineBlue, width: 1.3),
                  shape: RoundedRectangleBorder(borderRadius: buttonRadius),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'Cancel',
                    maxLines: 1,
                    style: actionLabelStyle.copyWith(color: _outlineBlue),
                  ),
                ),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.orange500,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  minimumSize: const Size(0, 48),
                  padding: ResponsiveLayout.symmetric(
                    ctx,
                    horizontal: 14,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(borderRadius: buttonRadius),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'Continue & Save',
                    maxLines: 1,
                    style: actionLabelStyle.copyWith(color: Colors.white),
                  ),
                ),
              ),
            ],
          );
        },
      );
      if (confirmed != true || !mounted) return;
    }

    final updated = (_baseProfile ??
            const ProfileModel(
              userId: '',
              fullName: '',
              email: '',
            ))
        .copyWith(
          fullName: _nameController.text.trim(),
          gradeLevel: _selectedGrade,
          academicStream: isGrade12 ? _selectedStream : null,
          clearAcademicStream: !isGrade12,
        );

    setState(() => _awaitingSave = true);
    context.read<ProfileBloc>().add(ProfileUpdateRequested(updated));
  }

  Future<void> _handleProfileUpdated(ProfileModel updated) async {
    final gradeChanged = _initialGrade != updated.gradeLevel ||
        _initialStream != updated.academicStream;

    if (gradeChanged) {
      await CacheManager.instance.clearAll();
    }

    if (!mounted) return;
    final authBloc = context.read<AuthBloc>();
    final authState = authBloc.state;
    if (authState is AuthAuthenticated && updated.gradeLevel != null) {
      final syncedUser = authState.user.copyWith(
        name: updated.fullName,
        avatarUrl: updated.avatarUrl,
        gradeLevel: updated.gradeLevel,
        academicStream: updated.academicStream,
        onboardingCompleted: true,
      );
      authBloc.add(
        AcademicProfileUpdated(
          gradeLevel: updated.gradeLevel!,
          stream: updated.academicStream,
          user: syncedUser,
        ),
      );
    }

    AppSnackBar.showSuccess(
      context,
      'Your profile has been updated.',
      title: 'Profile Saved',
    );
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  String? get _resolvedEmail {
    final profileEmail = _baseProfile?.email.trim() ?? '';
    if (profileEmail.isNotEmpty) return profileEmail;
    final authState = context.read<AuthBloc>().state;
    if (authState is AuthAuthenticated && authState.user.email.trim().isNotEmpty) {
      return authState.user.email.trim();
    }
    return null;
  }

  Future<void> _requestPasswordOtp() async {
    final email = _resolvedEmail;
    if (email == null) {
      AppSnackBar.showError(context, 'No email address found for your account.');
      return;
    }

    setState(() => _isSendingOtp = true);
    try {
      await context.read<AuthBloc>().authService.requestPasswordReset(email);
      if (!mounted) return;
      setState(() {
        _resetToken = null;
        _passwordStep = _PasswordChangeStep.verifyOtp;
      });
      AppSnackBar.showSuccess(
        context,
        'Verification code sent to $email.',
        title: 'Code Sent',
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      AppSnackBar.showError(context, 'Failed to send verification code.');
    } finally {
      if (mounted) setState(() => _isSendingOtp = false);
    }
  }

  Future<void> _verifyPasswordOtp() async {
    final email = _resolvedEmail;
    final otp = _otpController.text.trim();
    if (email == null) {
      AppSnackBar.showError(context, 'No email address found for your account.');
      return;
    }
    if (otp.length < 4) {
      AppSnackBar.showError(context, 'Enter the verification code sent to your email.');
      return;
    }

    setState(() => _isVerifyingOtp = true);
    try {
      final token = await context.read<AuthBloc>().authService.verifyOtp(
            email: email,
            otp: otp,
          );
      if (!mounted) return;
      setState(() {
        _resetToken = token;
        _passwordStep = _PasswordChangeStep.setNewPassword;
      });
      AppSnackBar.showSuccess(
        context,
        'Code verified. You can now set your new password.',
        title: 'OTP Verified',
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      AppSnackBar.showError(context, 'Invalid or expired verification code.');
    } finally {
      if (mounted) setState(() => _isVerifyingOtp = false);
    }
  }

  Future<void> _submitPasswordChange() async {
    final email = _resolvedEmail;
    final token = _resetToken;
    final next = _newPasswordController.text;
    final confirm = _confirmPasswordController.text;

    if (email == null || token == null || token.isEmpty) {
      setState(() => _passwordStep = _PasswordChangeStep.verifyOtp);
      AppSnackBar.showError(context, 'Please verify your OTP code first.');
      return;
    }
    if (next.length < 6) {
      AppSnackBar.showError(
        context,
        'New password must be at least 6 characters.',
      );
      return;
    }
    if (next != confirm) {
      AppSnackBar.showError(context, 'Passwords do not match.');
      return;
    }

    setState(() => _isChangingPassword = true);
    try {
      await context.read<AuthBloc>().authService.resetPassword(
            email: email,
            resetToken: token,
            newPassword: next,
          );
      if (!mounted) return;
      _otpController.clear();
      _newPasswordController.clear();
      _confirmPasswordController.clear();
      setState(() {
        _resetToken = null;
        _passwordStep = _PasswordChangeStep.requestOtp;
        _showPasswordSection = false;
      });
      AppSnackBar.showSuccess(
        context,
        'Your password has been updated successfully.',
        title: 'Password Updated',
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      AppSnackBar.showError(context, 'Failed to update password.');
    } finally {
      if (mounted) setState(() => _isChangingPassword = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayName = _nameController.text.trim().isNotEmpty
        ? _nameController.text.trim()
        : (_baseProfile?.fullName ?? '');
    final previewModel = (_baseProfile ??
            const ProfileModel(userId: '', fullName: '', email: ''))
        .copyWith(fullName: displayName);
    final contentMaxWidth = ResponsiveLayout.isTablet(context)
        ? 560.0
        : double.infinity;

    return BlocConsumer<ProfileBloc, ProfileState>(
      listener: (context, state) {
        if (!_awaitingSave) return;
        if (state is ProfileLoaded) {
          _awaitingSave = false;
          _handleProfileUpdated(state.profile);
        } else if (state is ProfileError) {
          _awaitingSave = false;
          AppSnackBar.showError(context, state.message);
        }
      },
      builder: (context, state) {
        final isSaving = _awaitingSave && state is ProfileLoading;

        return Scaffold(
          backgroundColor: const Color(0xFFF8F9FA),
          appBar: AppBar(
            backgroundColor: AppColors.brandPrimary,
            foregroundColor: Colors.white,
            elevation: 0,
            title: Text(
              'Edit Profile',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.headlineMd
                  .copyWith(
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  )
                  .responsive(context),
            ),
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: ResponsiveLayout.only(
                context,
                left: 16,
                top: 16,
                right: 16,
                bottom: 32,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: contentMaxWidth),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // ── Clean Avatar Header ─────────────────────────
                        _SectionCard(
                          child: Column(
                            children: [
                              ProfileAvatar(
                                profile: previewModel,
                                size: ResponsiveLayout.size(
                                  context,
                                  88.0,
                                  min: 76.0,
                                ),
                                showEditBadge: false,
                              ),
                              ResponsiveLayout.vGap(context, 12),
                              Text(
                                displayName.isNotEmpty
                                    ? displayName
                                    : 'Student',
                                textAlign: TextAlign.center,
                                style: AppTypography.titleMd
                                    .copyWith(
                                      color: AppColors.textPrimary,
                                      fontWeight: FontWeight.w600,
                                    )
                                    .responsive(context),
                              ),
                              if ((_baseProfile?.email ?? '')
                                  .isNotEmpty) ...[
                                ResponsiveLayout.vGap(context, 2),
                                Text(
                                  _baseProfile!.email,
                                  textAlign: TextAlign.center,
                                  style: AppTypography.labelMdMedium
                                      .copyWith(
                                        color: AppColors.textSecondary,
                                      )
                                      .responsive(context),
                                ),
                              ],
                            ],
                          ),
                        ),

                        ResponsiveLayout.vGap(context, 12),

                        // ── Personal & Academic Info (PUT /auth/profile) ─
                        _SectionCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Student Information',
                                style: AppTypography.titleMd
                                    .copyWith(
                                      color: AppColors.textPrimary,
                                      fontWeight: FontWeight.w600,
                                    )
                                    .responsive(context),
                              ),
                              ResponsiveLayout.vGap(context, 14),
                              TextFormField(
                                controller: _nameController,
                                textInputAction: TextInputAction.next,
                                onChanged: (_) => setState(() {}),
                                validator: (value) {
                                  final trimmed = value?.trim() ?? '';
                                  if (trimmed.length < 2) {
                                    return 'Please enter your full name (at least 2 characters).';
                                  }
                                  return null;
                                },
                                decoration: _inputDecoration(
                                  context,
                                  label: 'Full Name',
                                  hint: 'Enter your full name',
                                  icon: Icons.person_outline_rounded,
                                ),
                                style: AppTypography.bodyMd
                                    .copyWith(
                                      color: AppColors.textPrimary,
                                    )
                                    .responsive(context),
                              ),
                              ResponsiveLayout.vGap(context, 12),
                              _ReadOnlyInfoRow(
                                icon: Icons.email_outlined,
                                label: 'Email Address',
                                value: (_baseProfile?.email.isNotEmpty ?? false)
                                    ? _baseProfile!.email
                                    : 'Not available',
                              ),
                              if (_baseProfile?.schoolName != null &&
                                  _baseProfile!.schoolName!.trim().isNotEmpty) ...[
                                ResponsiveLayout.vGap(context, 10),
                                _ReadOnlyInfoRow(
                                  icon: Icons.apartment_rounded,
                                  label: 'School',
                                  value: _baseProfile!.schoolName!.trim(),
                                ),
                              ],
                              ResponsiveLayout.vGap(context, 16),
                              Text(
                                'Grade Level',
                                style: AppTypography.labelMdSemiBold
                                    .copyWith(
                                      fontFamily:
                                          AppTypography.fontFamilyPoppins,
                                      color: AppColors.textPrimary,
                                    )
                                    .responsive(context),
                              ),
                              ResponsiveLayout.vGap(context, 8),
                              Wrap(
                                spacing: ResponsiveLayout.size(context, 8),
                                runSpacing: ResponsiveLayout.size(context, 8),
                                children: _supportedGrades.map((grade) {
                                  final selected = _selectedGrade == grade;
                                  return _BlueOutlineSelectChip(
                                    label: grade.displayName,
                                    selected: selected,
                                    onTap: () {
                                      setState(() {
                                        _selectedGrade = grade;
                                        if (grade != GradeLevel.grade12) {
                                          _selectedStream = null;
                                        }
                                      });
                                    },
                                  );
                                }).toList(),
                              ),
                              if (_selectedGrade == GradeLevel.grade12) ...[
                                ResponsiveLayout.vGap(context, 16),
                                Text(
                                  'Academic Stream (Required for Grade 12)',
                                  style: AppTypography.labelMdSemiBold
                                      .copyWith(
                                        fontFamily:
                                            AppTypography.fontFamilyPoppins,
                                        color: AppColors.textPrimary,
                                      )
                                      .responsive(context),
                                ),
                                ResponsiveLayout.vGap(context, 8),
                                Wrap(
                                  spacing: ResponsiveLayout.size(context, 8),
                                  runSpacing:
                                      ResponsiveLayout.size(context, 8),
                                  children: AcademicStream.values.map((stream) {
                                    final selected = _selectedStream == stream;
                                    return _BlueOutlineSelectChip(
                                      label: stream.displayName,
                                      selected: selected,
                                      onTap: () => setState(
                                        () => _selectedStream = stream,
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ],
                            ],
                          ),
                        ),

                        ResponsiveLayout.vGap(context, 16),

                        // ── Major CTA: Save Changes (Full Orange) ───────
                        SizedBox(
                          height: ResponsiveLayout.size(
                            context,
                            50.0,
                            min: 48.0,
                          ),
                          child: ElevatedButton(
                            onPressed: isSaving ? null : _submitProfile,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.orange500,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 48),
                              padding: ResponsiveLayout.symmetric(
                                context,
                                horizontal: 16,
                                vertical: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  ResponsiveLayout.size(
                                    context,
                                    12.0,
                                    min: 10.0,
                                  ),
                                ),
                              ),
                              elevation: 0,
                            ),
                            child: isSaving
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: Colors.white,
                                    ),
                                  )
                                : FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      'Save Changes',
                                      maxLines: 1,
                                      style: AppTypography.labelMd
                                          .copyWith(
                                            fontFamily: AppTypography
                                                .fontFamilyPoppins,
                                            color: Colors.white,
                                            fontWeight: FontWeight.w600,
                                          )
                                          .responsive(context),
                                    ),
                                  ),
                          ),
                        ),

                        ResponsiveLayout.vGap(context, 16),

                        // ── Three-Stage Auth-Aligned Change Password Card
                        _SectionCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              InkWell(
                                borderRadius: BorderRadius.circular(
                                  ResponsiveLayout.size(
                                    context,
                                    8.0,
                                    min: 6.0,
                                  ),
                                ),
                                onTap: () => setState(
                                  () => _showPasswordSection =
                                      !_showPasswordSection,
                                ),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: 48,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.lock_reset_rounded,
                                        color: _outlineBlue,
                                        size: ResponsiveLayout.size(
                                          context,
                                          22.0,
                                          min: 20.0,
                                        ),
                                      ),
                                      ResponsiveLayout.hGap(context, 10),
                                      Expanded(
                                        child: Text(
                                          'Change Password',
                                          style: AppTypography.titleMd
                                              .copyWith(
                                                fontSize: 15,
                                                color: AppColors.textPrimary,
                                                fontWeight: FontWeight.w600,
                                              )
                                              .responsive(context),
                                        ),
                                      ),
                                      AnimatedRotation(
                                        turns: _showPasswordSection ? 0.25 : 0.0,
                                        duration: const Duration(
                                          milliseconds: 200,
                                        ),
                                        child: Icon(
                                          Icons.chevron_right_rounded,
                                          size: ResponsiveLayout.size(
                                            context,
                                            24.0,
                                            min: 22.0,
                                          ),
                                          color: const Color(0xFF94A3B8),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (_showPasswordSection) ...[
                                ResponsiveLayout.vGap(context, 14),
                                _StepProgressBar(
                                  currentStep: switch (_passwordStep) {
                                    _PasswordChangeStep.requestOtp => 1,
                                    _PasswordChangeStep.verifyOtp => 2,
                                    _PasswordChangeStep.setNewPassword => 3,
                                  },
                                ),
                                ResponsiveLayout.vGap(context, 14),
                                AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 220),
                                  child: switch (_passwordStep) {
                                    _PasswordChangeStep.requestOtp =>
                                      _buildPasswordStageOne(),
                                    _PasswordChangeStep.verifyOtp =>
                                      _buildPasswordStageTwo(),
                                    _PasswordChangeStep.setNewPassword =>
                                      _buildPasswordStageThree(),
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPasswordStageOne() {
    final email = _resolvedEmail ?? '';
    final buttonRadius = BorderRadius.circular(
      ResponsiveLayout.size(context, 12.0, min: 10.0),
    );
    final buttonTextStyle = AppTypography.labelMd
        .copyWith(
          fontFamily: AppTypography.fontFamilyPoppins,
          color: _outlineBlue,
          fontWeight: FontWeight.w600,
        )
        .responsive(context);
    return Column(
      key: const ValueKey('password-step-1'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Step 1 of 3: Verify Your Email',
          style: AppTypography.titleMd
              .copyWith(
                fontSize: 14,
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              )
              .responsive(context),
        ),
        ResponsiveLayout.vGap(context, 6),
        Text(
          email.isNotEmpty
              ? 'We will send a 6-digit verification code to $email to confirm your identity.'
              : 'We will send a 6-digit verification code to your email to confirm your identity.',
          style: AppTypography.labelMdMedium
              .copyWith(
                color: AppColors.textSecondary,
                height: 1.45,
              )
              .responsive(context),
        ),
        ResponsiveLayout.vGap(context, 14),
        SizedBox(
          height: ResponsiveLayout.size(context, 48.0, min: 48.0),
          child: OutlinedButton.icon(
            onPressed: _isSendingOtp ? null : _requestPasswordOtp,
            icon: _isSendingOtp
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _outlineBlue,
                    ),
                  )
                : Icon(
                    Icons.mark_email_read_outlined,
                    size: ResponsiveLayout.size(context, 18.0, min: 16.0),
                  ),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'Send Verification Code',
                maxLines: 1,
                style: buttonTextStyle,
              ),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: _outlineBlue,
              minimumSize: const Size(0, 48),
              padding: ResponsiveLayout.symmetric(
                context,
                horizontal: 12,
                vertical: 10,
              ),
              side: const BorderSide(color: _outlineBlue, width: 1.4),
              shape: RoundedRectangleBorder(borderRadius: buttonRadius),
            ),
          ),
        ),
        ResponsiveLayout.vGap(context, 8),
        Align(
          alignment: Alignment.center,
          child: TextButton(
            onPressed: () => setState(
              () => _passwordStep = _PasswordChangeStep.verifyOtp,
            ),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 48),
              padding: ResponsiveLayout.symmetric(
                context,
                horizontal: 12,
                vertical: 8,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'Already received a code? Verify OTP',
                maxLines: 1,
                style: AppTypography.labelMdSemiBold
                    .copyWith(
                      fontFamily: AppTypography.fontFamilyPoppins,
                      color: _outlineBlue,
                    )
                    .responsive(context),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPasswordStageTwo() {
    final email = _resolvedEmail ?? 'your email';
    final buttonRadius = BorderRadius.circular(
      ResponsiveLayout.size(context, 12.0, min: 10.0),
    );
    final buttonTextStyle = AppTypography.labelMd
        .copyWith(
          fontFamily: AppTypography.fontFamilyPoppins,
          color: _outlineBlue,
          fontWeight: FontWeight.w600,
        )
        .responsive(context);
    final textLinkStyle = AppTypography.labelMdSemiBold
        .copyWith(fontFamily: AppTypography.fontFamilyPoppins)
        .responsive(context);
    return Column(
      key: const ValueKey('password-step-2'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Step 2 of 3: Verify OTP Code',
          style: AppTypography.titleMd
              .copyWith(
                fontSize: 14,
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              )
              .responsive(context),
        ),
        ResponsiveLayout.vGap(context, 6),
        Text(
          'Enter the 6-digit verification code sent to $email.',
          style: AppTypography.labelMdMedium
              .copyWith(
                color: AppColors.textSecondary,
                height: 1.45,
              )
              .responsive(context),
        ),
        ResponsiveLayout.vGap(context, 12),
        TextField(
          controller: _otpController,
          keyboardType: TextInputType.number,
          style: AppTypography.bodyMd
              .copyWith(color: AppColors.textPrimary)
              .responsive(context),
          decoration: _inputDecoration(
            context,
            label: 'Verification Code (OTP)',
            hint: '6-digit code from email',
            icon: Icons.pin_outlined,
          ),
        ),
        ResponsiveLayout.vGap(context, 14),
        SizedBox(
          height: ResponsiveLayout.size(context, 48.0, min: 48.0),
          child: OutlinedButton(
            onPressed: _isVerifyingOtp ? null : _verifyPasswordOtp,
            style: OutlinedButton.styleFrom(
              foregroundColor: _outlineBlue,
              minimumSize: const Size(0, 48),
              padding: ResponsiveLayout.symmetric(
                context,
                horizontal: 12,
                vertical: 10,
              ),
              side: const BorderSide(color: _outlineBlue, width: 1.4),
              shape: RoundedRectangleBorder(borderRadius: buttonRadius),
            ),
            child: _isVerifyingOtp
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _outlineBlue,
                    ),
                  )
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'Verify Code',
                      maxLines: 1,
                      style: buttonTextStyle,
                    ),
                  ),
          ),
        ),
        ResponsiveLayout.vGap(context, 6),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: ResponsiveLayout.size(context, 8),
          runSpacing: ResponsiveLayout.size(context, 4),
          children: [
            TextButton(
              onPressed: () => setState(
                () => _passwordStep = _PasswordChangeStep.requestOtp,
              ),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 48),
                padding: ResponsiveLayout.symmetric(
                  context,
                  horizontal: 12,
                  vertical: 8,
                ),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Back',
                  maxLines: 1,
                  style: textLinkStyle.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),
            TextButton(
              onPressed: _isSendingOtp ? null : _requestPasswordOtp,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 48),
                padding: ResponsiveLayout.symmetric(
                  context,
                  horizontal: 12,
                  vertical: 8,
                ),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Resend Code',
                  maxLines: 1,
                  style: textLinkStyle.copyWith(color: _outlineBlue),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPasswordStageThree() {
    final buttonRadius = BorderRadius.circular(
      ResponsiveLayout.size(context, 12.0, min: 10.0),
    );
    final buttonTextStyle = AppTypography.labelMd
        .copyWith(
          fontFamily: AppTypography.fontFamilyPoppins,
          color: _outlineBlue,
          fontWeight: FontWeight.w600,
        )
        .responsive(context);
    final fieldTextStyle = AppTypography.bodyMd
        .copyWith(color: AppColors.textPrimary)
        .responsive(context);
    final suffixIconSize = ResponsiveLayout.size(context, 22.0, min: 20.0);
    return Column(
      key: const ValueKey('password-step-3'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Step 3 of 3: Set New Password',
          style: AppTypography.titleMd
              .copyWith(
                fontSize: 14,
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              )
              .responsive(context),
        ),
        ResponsiveLayout.vGap(context, 6),
        Text(
          'Your email code is verified. Enter and confirm your new password below.',
          style: AppTypography.labelMdMedium
              .copyWith(
                color: AppColors.textSecondary,
                height: 1.45,
              )
              .responsive(context),
        ),
        ResponsiveLayout.vGap(context, 12),
        TextField(
          controller: _newPasswordController,
          obscureText: _obscureNew,
          style: fieldTextStyle,
          decoration: _inputDecoration(
            context,
            label: 'New Password',
            hint: 'At least 6 characters',
            icon: Icons.vpn_key_outlined,
            suffixIcon: IconButton(
              icon: Icon(
                _obscureNew
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: suffixIconSize,
              ),
              onPressed: () => setState(() => _obscureNew = !_obscureNew),
            ),
          ),
        ),
        ResponsiveLayout.vGap(context, 10),
        TextField(
          controller: _confirmPasswordController,
          obscureText: _obscureConfirm,
          style: fieldTextStyle,
          decoration: _inputDecoration(
            context,
            label: 'Confirm New Password',
            hint: 'Re-enter new password',
            icon: Icons.lock_outline_rounded,
            suffixIcon: IconButton(
              icon: Icon(
                _obscureConfirm
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: suffixIconSize,
              ),
              onPressed: () =>
                  setState(() => _obscureConfirm = !_obscureConfirm),
            ),
          ),
        ),
        ResponsiveLayout.vGap(context, 14),
        SizedBox(
          height: ResponsiveLayout.size(context, 48.0, min: 48.0),
          child: OutlinedButton(
            onPressed: _isChangingPassword ? null : _submitPasswordChange,
            style: OutlinedButton.styleFrom(
              foregroundColor: _outlineBlue,
              minimumSize: const Size(0, 48),
              padding: ResponsiveLayout.symmetric(
                context,
                horizontal: 12,
                vertical: 10,
              ),
              side: const BorderSide(color: _outlineBlue, width: 1.4),
              shape: RoundedRectangleBorder(borderRadius: buttonRadius),
            ),
            child: _isChangingPassword
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _outlineBlue,
                    ),
                  )
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'Update Password',
                      maxLines: 1,
                      style: buttonTextStyle,
                    ),
                  ),
          ),
        ),
        ResponsiveLayout.vGap(context, 6),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => setState(() {
              _resetToken = null;
              _passwordStep = _PasswordChangeStep.verifyOtp;
            }),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 48),
              padding: ResponsiveLayout.symmetric(
                context,
                horizontal: 12,
                vertical: 8,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'Back to OTP Verification',
                maxLines: 1,
                style: AppTypography.labelMdSemiBold
                    .copyWith(
                      fontFamily: AppTypography.fontFamilyPoppins,
                      color: AppColors.textSecondary,
                    )
                    .responsive(context),
              ),
            ),
          ),
        ),
      ],
    );
  }

  InputDecoration _inputDecoration(
    BuildContext context, {
    required String label,
    required String hint,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    final radius = BorderRadius.circular(
      ResponsiveLayout.size(context, 12.0, min: 10.0),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: AppTypography.bodyMdMedium
          .copyWith(color: AppColors.textSecondary)
          .responsive(context),
      floatingLabelStyle: AppTypography.labelMdMedium
          .copyWith(color: _outlineBlue)
          .responsive(context),
      hintStyle: AppTypography.bodyMd
          .copyWith(color: const Color(0xFF94A3B8))
          .responsive(context),
      errorMaxLines: 3,
      prefixIcon: Icon(
        icon,
        size: ResponsiveLayout.size(context, 20.0, min: 18.0),
        color: _outlineBlue,
      ),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      contentPadding: ResponsiveLayout.symmetric(
        context,
        horizontal: 14,
        vertical: 14,
      ),
      border: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: _outlineBlue, width: 1.5),
      ),
    );
  }
}

class _BlueOutlineSelectChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _BlueOutlineSelectChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(
      ResponsiveLayout.size(context, 10.0, min: 8.0),
    );
    return InkWell(
      onTap: onTap,
      borderRadius: radius,
      child: Container(
        padding: ResponsiveLayout.symmetric(
          context,
          horizontal: 14,
          vertical: 9,
        ),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFEFF6FF) : Colors.white,
          borderRadius: radius,
          border: Border.all(
            color: selected ? _outlineBlue : const Color(0xFFE2E8F0),
            width: selected ? 1.5 : 1.0,
          ),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32, minWidth: 44),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: AppTypography.labelMdMedium
                  .copyWith(
                    fontFamily: AppTypography.fontFamilyPoppins,
                    color: selected
                        ? _outlineBlue
                        : AppColors.textPrimary,
                    fontWeight:
                        selected ? FontWeight.w600 : FontWeight.w500,
                  )
                  .responsive(context),
            ),
          ),
        ),
      ),
    );
  }
}

class _StepProgressBar extends StatelessWidget {
  final int currentStep;

  const _StepProgressBar({required this.currentStep});

  @override
  Widget build(BuildContext context) {
    final barHeight = ResponsiveLayout.size(context, 4.0, min: 3.0);
    return Row(
      children: [
        for (var step = 1; step <= 3; step++) ...[
          if (step > 1) ResponsiveLayout.hGap(context, 8),
          Expanded(
            child: Container(
              height: barHeight,
              decoration: BoxDecoration(
                color: currentStep >= step
                    ? _outlineBlue
                    : const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  final Widget child;

  const _SectionCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(
          ResponsiveLayout.size(context, 16.0, min: 12.0),
        ),
        border: Border.all(color: const Color(0xFFE5E7EB)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: ResponsiveLayout.all(context, 16),
      child: child,
    );
  }
}

class _ReadOnlyInfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _ReadOnlyInfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: ResponsiveLayout.symmetric(
        context,
        horizontal: 14,
        vertical: 12,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(
          ResponsiveLayout.size(context, 12.0, min: 10.0),
        ),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            size: ResponsiveLayout.size(context, 20.0, min: 18.0),
            color: AppColors.textSecondary,
          ),
          ResponsiveLayout.hGap(context, 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppTypography.labelSm
                      .copyWith(color: AppColors.textSecondary)
                      .responsive(context),
                ),
                ResponsiveLayout.vGap(context, 2),
                Text(
                  value,
                  style: AppTypography.bodyMdMedium
                      .copyWith(
                        fontFamily: AppTypography.fontFamilyPoppins,
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w500,
                      )
                      .responsive(context),
                ),
              ],
            ),
          ),
          ResponsiveLayout.hGap(context, 8),
          Icon(
            Icons.lock_outline_rounded,
            size: ResponsiveLayout.size(context, 16.0, min: 14.0),
            color: const Color(0xFF94A3B8),
          ),
        ],
      ),
    );
  }
}
