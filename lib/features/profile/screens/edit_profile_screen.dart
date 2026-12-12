import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/cache/cache_manager.dart';
import '../../../core/constants/academic_stream.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/constants/grade_level.dart';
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
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            'Change Grade or Stream?',
            style: AppTypography.titleMd.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          content: Text(
            'Switching your grade or stream updates your subjects, exam papers, and short notes. '
            'Paid bundles or school access unlocked for your previous grade may not apply to the new grade.',
            style: AppTypography.bodyMd.copyWith(
              color: AppColors.textSecondary,
              height: 1.45,
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              style: OutlinedButton.styleFrom(
                foregroundColor: _outlineBlue,
                side: const BorderSide(color: _outlineBlue, width: 1.3),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                'Cancel',
                style: AppTypography.labelMd.copyWith(
                  fontFamily: AppTypography.fontFamilyPoppins,
                  color: _outlineBlue,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.orange500,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                'Continue & Save',
                style: AppTypography.labelMd.copyWith(
                  fontFamily: AppTypography.fontFamilyPoppins,
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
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
              style: AppTypography.headlineMd.copyWith(
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ── Clean Avatar Header ─────────────────────────────────
                    _SectionCard(
                      child: Column(
                        children: [
                          ProfileAvatar(
                            profile: previewModel,
                            size: 88,
                            showEditBadge: false,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            displayName.isNotEmpty ? displayName : 'Student',
                            style: AppTypography.titleMd.copyWith(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if ((_baseProfile?.email ?? '').isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              _baseProfile!.email,
                              style: AppTypography.labelMdMedium.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // ── Personal & Academic Info (PUT /auth/profile) ─────────
                    _SectionCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Student Information',
                            style: AppTypography.titleMd.copyWith(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 14),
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
                              label: 'Full Name',
                              hint: 'Enter your full name',
                              icon: Icons.person_outline_rounded,
                            ),
                            style: AppTypography.bodyMd.copyWith(
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _ReadOnlyInfoRow(
                            icon: Icons.email_outlined,
                            label: 'Email Address',
                            value: (_baseProfile?.email.isNotEmpty ?? false)
                                ? _baseProfile!.email
                                : 'Not available',
                          ),
                          if (_baseProfile?.schoolName != null &&
                              _baseProfile!.schoolName!.trim().isNotEmpty) ...[
                            const SizedBox(height: 10),
                            _ReadOnlyInfoRow(
                              icon: Icons.apartment_rounded,
                              label: 'School',
                              value: _baseProfile!.schoolName!.trim(),
                            ),
                          ],
                          const SizedBox(height: 16),
                          Text(
                            'Grade Level',
                            style: AppTypography.labelMdSemiBold.copyWith(
                              fontFamily: AppTypography.fontFamilyPoppins,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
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
                            const SizedBox(height: 16),
                            Text(
                              'Academic Stream (Required for Grade 12)',
                              style: AppTypography.labelMdSemiBold.copyWith(
                                fontFamily: AppTypography.fontFamilyPoppins,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: AcademicStream.values.map((stream) {
                                final selected = _selectedStream == stream;
                                return _BlueOutlineSelectChip(
                                  label: stream.displayName,
                                  selected: selected,
                                  onTap: () =>
                                      setState(() => _selectedStream = stream),
                                );
                              }).toList(),
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // ── Major CTA: Save Changes (Full Orange) ───────────────
                    SizedBox(
                      height: 50,
                      child: ElevatedButton(
                        onPressed: isSaving ? null : _submitProfile,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.orange500,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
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
                            : Text(
                                'Save Changes',
                                style: AppTypography.labelMd.copyWith(
                                  fontFamily: AppTypography.fontFamilyPoppins,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ),

                    const SizedBox(height: 16),

                    // ── Three-Stage Auth-Aligned Change Password Card ───────
                    _SectionCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => setState(
                              () => _showPasswordSection = !_showPasswordSection,
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.lock_reset_rounded,
                                  color: _outlineBlue,
                                  size: 22,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Change Password',
                                    style: AppTypography.titleMd.copyWith(
                                      fontSize: 15,
                                      color: AppColors.textPrimary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                AnimatedRotation(
                                  turns: _showPasswordSection ? 0.25 : 0.0,
                                  duration: const Duration(milliseconds: 200),
                                  child: const Icon(
                                    Icons.chevron_right_rounded,
                                    color: Color(0xFF94A3B8),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_showPasswordSection) ...[
                            const SizedBox(height: 14),
                            _StepProgressBar(
                              currentStep: switch (_passwordStep) {
                                _PasswordChangeStep.requestOtp => 1,
                                _PasswordChangeStep.verifyOtp => 2,
                                _PasswordChangeStep.setNewPassword => 3,
                              },
                            ),
                            const SizedBox(height: 14),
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
        );
      },
    );
  }

  Widget _buildPasswordStageOne() {
    final email = _resolvedEmail ?? '';
    return Column(
      key: const ValueKey('password-step-1'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Step 1 of 3: Verify Your Email',
          style: AppTypography.titleMd.copyWith(
            fontSize: 14,
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          email.isNotEmpty
              ? 'We will send a 6-digit verification code to $email to confirm your identity.'
              : 'We will send a 6-digit verification code to your email to confirm your identity.',
          style: AppTypography.labelMdMedium.copyWith(
            color: AppColors.textSecondary,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 46,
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
                : const Icon(Icons.mark_email_read_outlined, size: 18),
            label: Text(
              'Send Verification Code',
              style: AppTypography.labelMd.copyWith(
                fontFamily: AppTypography.fontFamilyPoppins,
                color: _outlineBlue,
                fontWeight: FontWeight.w600,
              ),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: _outlineBlue,
              side: const BorderSide(color: _outlineBlue, width: 1.4),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.center,
          child: TextButton(
            onPressed: () => setState(
              () => _passwordStep = _PasswordChangeStep.verifyOtp,
            ),
            child: Text(
              'Already received a code? Verify OTP',
              style: AppTypography.labelMdSemiBold.copyWith(
                fontFamily: AppTypography.fontFamilyPoppins,
                color: _outlineBlue,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPasswordStageTwo() {
    final email = _resolvedEmail ?? 'your email';
    return Column(
      key: const ValueKey('password-step-2'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Step 2 of 3: Verify OTP Code',
          style: AppTypography.titleMd.copyWith(
            fontSize: 14,
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Enter the 6-digit verification code sent to $email.',
          style: AppTypography.labelMdMedium.copyWith(
            color: AppColors.textSecondary,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _otpController,
          keyboardType: TextInputType.number,
          decoration: _inputDecoration(
            label: 'Verification Code (OTP)',
            hint: '6-digit code from email',
            icon: Icons.pin_outlined,
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 46,
          child: OutlinedButton(
            onPressed: _isVerifyingOtp ? null : _verifyPasswordOtp,
            style: OutlinedButton.styleFrom(
              foregroundColor: _outlineBlue,
              side: const BorderSide(color: _outlineBlue, width: 1.4),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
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
                : Text(
                    'Verify Code',
                    style: AppTypography.labelMd.copyWith(
                      fontFamily: AppTypography.fontFamilyPoppins,
                      color: _outlineBlue,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: () => setState(
                () => _passwordStep = _PasswordChangeStep.requestOtp,
              ),
              child: Text(
                'Back',
                style: AppTypography.labelMdSemiBold.copyWith(
                  fontFamily: AppTypography.fontFamilyPoppins,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            TextButton(
              onPressed: _isSendingOtp ? null : _requestPasswordOtp,
              child: Text(
                'Resend Code',
                style: AppTypography.labelMdSemiBold.copyWith(
                  fontFamily: AppTypography.fontFamilyPoppins,
                  color: _outlineBlue,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPasswordStageThree() {
    return Column(
      key: const ValueKey('password-step-3'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Step 3 of 3: Set New Password',
          style: AppTypography.titleMd.copyWith(
            fontSize: 14,
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Your email code is verified. Enter and confirm your new password below.',
          style: AppTypography.labelMdMedium.copyWith(
            color: AppColors.textSecondary,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _newPasswordController,
          obscureText: _obscureNew,
          decoration: _inputDecoration(
            label: 'New Password',
            hint: 'At least 6 characters',
            icon: Icons.vpn_key_outlined,
            suffixIcon: IconButton(
              icon: Icon(
                _obscureNew
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
              onPressed: () => setState(() => _obscureNew = !_obscureNew),
            ),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _confirmPasswordController,
          obscureText: _obscureConfirm,
          decoration: _inputDecoration(
            label: 'Confirm New Password',
            hint: 'Re-enter new password',
            icon: Icons.lock_outline_rounded,
            suffixIcon: IconButton(
              icon: Icon(
                _obscureConfirm
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
              onPressed: () =>
                  setState(() => _obscureConfirm = !_obscureConfirm),
            ),
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 46,
          child: OutlinedButton(
            onPressed: _isChangingPassword ? null : _submitPasswordChange,
            style: OutlinedButton.styleFrom(
              foregroundColor: _outlineBlue,
              side: const BorderSide(color: _outlineBlue, width: 1.4),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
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
                : Text(
                    'Update Password',
                    style: AppTypography.labelMd.copyWith(
                      fontFamily: AppTypography.fontFamilyPoppins,
                      color: _outlineBlue,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => setState(() {
              _resetToken = null;
              _passwordStep = _PasswordChangeStep.verifyOtp;
            }),
            child: Text(
              'Back to OTP Verification',
              style: AppTypography.labelMdSemiBold.copyWith(
                fontFamily: AppTypography.fontFamilyPoppins,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ],
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    required String hint,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, size: 20, color: _outlineBlue),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFEFF6FF) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? _outlineBlue : const Color(0xFFE2E8F0),
            width: selected ? 1.5 : 1.0,
          ),
        ),
        child: Text(
          label,
          style: AppTypography.labelMdMedium.copyWith(
            fontFamily: AppTypography.fontFamilyPoppins,
            color: selected ? _outlineBlue : AppColors.textPrimary,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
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
    return Row(
      children: [
        for (var step = 1; step <= 3; step++) ...[
          if (step > 1) const SizedBox(width: 8),
          Expanded(
            child: Container(
              height: 4,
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
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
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
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppColors.textSecondary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppTypography.labelSm.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: AppTypography.bodyMdMedium.copyWith(
                    fontFamily: AppTypography.fontFamilyPoppins,
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.lock_outline_rounded,
            size: 16,
            color: Color(0xFF94A3B8),
          ),
        ],
      ),
    );
  }
}
