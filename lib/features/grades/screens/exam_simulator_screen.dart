import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/cache/cache_response.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/constants/asset_constants.dart';
import '../../../core/storage/shared_prefs_storage.dart';
import '../../../core/storage/storage_keys.dart';
import '../../../core/router/route_names.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../../../core/widgets/dot_lottie_loading_widget.dart';
import '../../authentication/bloc/auth_bloc.dart';
import '../models/national_exam_dashboard_model.dart';
import '../services/national_exam_service.dart';
import '../widgets/exam_header_skeleton.dart';
import '../widgets/grade_screen_shell.dart';

/// Grade 12 National University Entrance Exam Preparation & Simulator Screen.
/// Displays live integrated data from the backend with zero hardcoded fallbacks.
class ExamSimulatorScreen extends StatefulWidget {
  final NationalExamDashboardModel? initialDashboardData;
  final bool showBottomNav;
  final NationalExamService? examService;

  const ExamSimulatorScreen({
    super.key,
    this.initialDashboardData,
    this.showBottomNav = false,
    this.examService,
  });

  @override
  State<ExamSimulatorScreen> createState() => _ExamSimulatorScreenState();
}

/// Backward compatibility alias for Grade 12 references
typedef Grade12MatricExamScreen = ExamSimulatorScreen;

class _ExamSimulatorScreenState extends State<ExamSimulatorScreen> {
  int _selectedBottomNavIndex = 0;
  bool _isLoading = true;
  String? _errorMessage;
  NationalExamDashboardModel? _dashboardData;

  static const Color _primaryBlue = AppColors.brandPrimary;
  static const Color _pageBackground = AppColors.surfaceApp;
  static const Color _orangeAccent = AppColors.accentHover;
  static const Color _emeraldGreen = AppColors.success;
  static const Color _textPrimary = AppColors.textPrimary;
  static const Color _textSecondary = AppColors.textSecondary;
  static const Color _cardBorder = AppColors.containerHigh;

  late final NationalExamService _examService =
      widget.examService ?? NationalExamService();

  late final ScrollController _scrollController = ScrollController();

  StreamSubscription<CacheResponse<NationalExamDashboardModel>>?
  _dashboardSubscription;

  @override
  void initState() {
    super.initState();
    NationalExamService.examStateVersion.addListener(_onExamStateChanged);
    if (widget.initialDashboardData != null) {
      _dashboardData = widget.initialDashboardData;
      _isLoading = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showWelcomeSnackbarOnce();
      });
    } else {
      _loadDashboardWithCache();
    }
  }

  @override
  void dispose() {
    NationalExamService.examStateVersion.removeListener(_onExamStateChanged);
    _dashboardSubscription?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _onExamStateChanged() {
    if (!mounted || widget.initialDashboardData != null) return;
    _loadDashboardWithCache(isPullToRefresh: true, silentRefresh: true);
  }

  /// Loads dashboard data using the centralized CacheManager via NationalExamService.
  Future<void> _loadDashboardWithCache({
    bool isPullToRefresh = false,
    bool silentRefresh = false,
  }) {
    final completer = Completer<void>();

    if (_dashboardData == null && !isPullToRefresh) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    _dashboardSubscription?.cancel();
    _dashboardSubscription = _examService
        .watchDashboard(
          forceRefresh: isPullToRefresh,
          expectedGradeLevel: _authenticatedGradeLevel(),
          expectedStream: _authenticatedStream(),
        )
        .listen(
          (response) {
            if (!mounted) {
              if (!completer.isCompleted) completer.complete();
              return;
            }
            final data = response.data;
            final authenticatedGrade = _authenticatedGradeLevel();

            if (!_supportsNationalExams(data.student.gradeLevel)) {
              setState(() {
                _isLoading = false;
                _errorMessage =
                    'National exams are available for Grades 6, 8, and 12 only.';
              });
              if (!completer.isCompleted) completer.complete();
              return;
            }

            if (authenticatedGrade != null &&
                data.student.gradeLevel != authenticatedGrade) {
              setState(() {
                _isLoading = false;
                _errorMessage =
                    'The exam content does not match your selected grade.';
              });
              if (!completer.isCompleted) completer.complete();
              return;
            }

            setState(() {
              _dashboardData = data;
              _isLoading = false;
              _errorMessage = null;
            });
            _showWelcomeSnackbarOnce();

            if (response.backgroundError != null &&
                isPullToRefresh &&
                !silentRefresh) {
              AppSnackBar.showError(
                context,
                'Could not refresh live exam data. Showing cached offline data.',
              );
            }

            // When data has arrived from network or if not pull-to-refresh, complete the spinner
            if (response.source == CacheSource.network ||
                response.backgroundError != null ||
                !isPullToRefresh) {
              if (!completer.isCompleted) completer.complete();
            }
          },
          onError: (e) {
            if (!mounted) {
              if (!completer.isCompleted) completer.complete();
              return;
            }
            final errorMsg = e.toString().replaceFirst('Exception: ', '');
            if (isPullToRefresh && !silentRefresh) {
              AppSnackBar.showError(
                context,
                'Could not refresh live exam data. Showing cached offline data.',
              );
            } else if (_dashboardData == null) {
              setState(() {
                _isLoading = false;
                _errorMessage = errorMsg;
              });
            }
            if (!completer.isCompleted) completer.complete();
          },
        );

    return completer.future;
  }

  Future<void> _loadDashboardData({bool isPullToRefresh = false}) async {
    await _loadDashboardWithCache(isPullToRefresh: isPullToRefresh);
  }

  // TEMP DEBUG: remove this method together with the "Replay Loading" button.
  Future<void> _debugReplayLoading() async {
    final previousData = _dashboardData;
    if (previousData == null) return;

    _dashboardSubscription?.cancel();
    setState(() {
      _dashboardData = null;
      _isLoading = true;
      _errorMessage = null;
    });

    await Future.delayed(const Duration(seconds: 4));
    if (!mounted) return;

    setState(() {
      _dashboardData = previousData;
      _isLoading = false;
      _errorMessage = null;
    });
  }

  int? _authenticatedGradeLevel() {
    try {
      final state = context.read<AuthBloc>().state;
      if (state is AuthAuthenticated) {
        return state.user.gradeLevel?.numericValue;
      }
    } catch (_) {
      // Widget tests and preview screens may not provide an AuthBloc.
    }
    return null;
  }

  String? _authenticatedStream() {
    try {
      final state = context.read<AuthBloc>().state;
      if (state is AuthAuthenticated) {
        return state.user.academicStream?.name.toUpperCase();
      }
    } catch (_) {
      // Widget tests and preview screens may not provide an AuthBloc.
    }
    return null;
  }

  bool _supportsNationalExams(int gradeLevel) =>
      gradeLevel == 6 || gradeLevel == 8 || gradeLevel == 12;

  void _showWelcomeSnackbarOnce() async {
    final storage = SharedPrefsStorage.instanceOrNull;
    if (storage == null) return;
    final alreadySeen =
        await storage.getBool(StorageKeys.hasSeenWelcomeSnackbar) ?? false;
    if (alreadySeen || !mounted) return;

    // Resolve student info: Priority 1 = loaded dashboard data, Priority 2 = AuthBloc authenticated user
    String? resolvedName;
    int? resolvedGrade;
    String? resolvedStream;

    final student = _dashboardData?.student;
    if (student != null) {
      if (student.name.trim().isNotEmpty) resolvedName = student.name.trim();
      if (student.gradeLevel > 0) resolvedGrade = student.gradeLevel;
      if (student.stream.trim().isNotEmpty) {
        resolvedStream = student.stream.trim();
      }
    }

    if (resolvedName == null || resolvedGrade == null) {
      try {
        final authState = context.read<AuthBloc>().state;
        if (authState is AuthAuthenticated) {
          if (resolvedName == null && authState.user.name.trim().isNotEmpty) {
            resolvedName = authState.user.name.trim();
          }
          resolvedGrade ??= authState.user.gradeLevel?.numericValue;
          resolvedStream ??= authState.user.academicStream?.name;
        }
      } catch (_) {}
    }

    // Do NOT trigger with hardcoded fallback if data hasn't finished loading yet
    if (resolvedName == null &&
        resolvedGrade == null &&
        _dashboardData == null) {
      return;
    }

    await storage.setBool(StorageKeys.hasSeenWelcomeSnackbar, value: true);
    if (!mounted) return;

    final name = (resolvedName != null && resolvedName.isNotEmpty)
        ? resolvedName
        : 'Student';
    final grade = resolvedGrade ?? 12;

    final String subtitle;
    if (grade == 12 && resolvedStream != null && resolvedStream.isNotEmpty) {
      final streamName = resolvedStream.toUpperCase() == 'SOCIAL'
          ? 'Social'
          : 'Natural';
      subtitle = 'Grade 12 • $streamName Science';
    } else {
      subtitle = 'Grade $grade';
    }

    AppSnackBar.showWelcome(context, name: name, subtitle: subtitle);
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;
    final hasBannerExam = _dashboardData?.bannerExam != null;

    // Locked Screen: Prevents popping out to unauthenticated screens.
    // User can only leave via explicit logout from Profile screen.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        // Intercept system back navigation
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
        ),
        child: Scaffold(
          extendBody: true,
          backgroundColor: _pageBackground,
          body: Stack(
            children: [
              RefreshIndicator(
                color: _primaryBlue,
                backgroundColor: Colors.white,
                edgeOffset: topPadding,
                onRefresh: () => _loadDashboardData(isPullToRefresh: true),
                child: SingleChildScrollView(
                  controller: _scrollController,
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: ClampingScrollPhysics(),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // ==========================================
                      // TOP ROYAL BLUE HEADER SECTION (ORIGINAL FLOATING CARD LAYOUT)
                      // ==========================================
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: double.infinity,
                            height:
                                topPadding +
                                (_isLoading && _dashboardData == null
                                    ? 145
                                    : hasBannerExam
                                    ? 195
                                    : 125),
                            color: _primaryBlue,
                          ),
                          Padding(
                            padding: EdgeInsets.only(top: topPadding),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildCustomAppBar(context),
                                const SizedBox(height: 12),
                                if (_isLoading && _dashboardData == null) ...[
                                  const ExamHeaderSkeleton(),
                                  const SizedBox(height: 10),
                                ] else if (_dashboardData != null) ...[
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                    ),
                                    child: _buildWelcomeBanner(),
                                  ),
                                  if (hasBannerExam) ...[
                                    const SizedBox(height: 14),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                      ),
                                      child: _buildActiveExamCard(context),
                                    ),
                                  ],
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),

                      // ==========================================
                      // EXAM SUBJECTS SECTION HEADER
                      // ==========================================
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Text(
                                  'Exam Subjects',
                                  style: const TextStyle(
                                    fontFamily: AppTypography.fontFamilyPoppins,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                    color: _textPrimary,
                                    letterSpacing: -0.2,
                                  ).responsive(context),
                                ),
                                Text(
                                  '${_dashboardData?.subjects.length ?? _displaySubjects.length} Subjects',
                                  style: const TextStyle(
                                    fontFamily:
                                        AppTypography.fontFamilyOpenSans,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                    color: Color(0xFF2563EB),
                                  ).responsive(context),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Tap a subject to practice real past national exam papers by year.',
                              style: const TextStyle(
                                fontFamily: AppTypography.fontFamilyOpenSans,
                                fontSize: 12,
                                fontWeight: FontWeight.w400,
                                color: _textSecondary,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),

                      // ==========================================
                      // BODY / SUBJECT CARDS / LOADING
                      // ==========================================
                      if (_isLoading && _dashboardData == null) ...[
                        Builder(
                          builder: (context) {
                            final screenHeight = MediaQuery.of(
                              context,
                            ).size.height;
                            final bottomNavHeight =
                                kBottomNavigationBarHeight +
                                MediaQuery.of(context).padding.bottom;
                            // Approximate header height: topPadding + skeleton header (~145) + section header (~60)
                            final headerHeight = topPadding + 145 + 60;
                            final remainingHeight =
                                screenHeight - headerHeight - bottomNavHeight;
                            return SizedBox(
                              height: remainingHeight > 280
                                  ? remainingHeight
                                  : 280,
                              child: const Center(
                                child: DotLottieLoadingWidget(
                                  assetPath: AssetConstants.loadingAnimation1,
                                  color: AppColors.orange500,
                                  size: 200,
                                ),
                              ),
                            );
                          },
                        ),
                      ] else if (_errorMessage != null &&
                          _dashboardData == null) ...[
                        _buildErrorState(),
                      ] else if (_displaySubjects.isEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 32,
                          ),
                          child: Center(
                            child: Text(
                              'No exam subjects found for your grade level.',
                              style: const TextStyle(
                                fontFamily: AppTypography.fontFamilyOpenSans,
                                fontSize: 13,
                                color: _textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ] else ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Column(
                            children: _displaySubjects.map((subject) {
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _buildSubjectCard(context, subject),
                              );
                            }).toList(),
                          ),
                        ),
                      ],

                      const SizedBox(height: 108),
                    ],
                  ),
                ),
              ),

              // ==========================================
              // YOUTUBE-STYLE FROSTED STATUS BAR PROTECTION
              // Smoothly fades in when user scrolls down so OS icons are always readable
              // ==========================================
              AnimatedBuilder(
                animation: _scrollController,
                builder: (context, _) {
                  final double offset = _scrollController.hasClients
                      ? _scrollController.offset
                      : 0.0;
                  // Only appear when scrolling past the blue area
                  final double opacity = ((offset - 20) / 60.0).clamp(0.0, 1.0);
                  if (opacity <= 0.0) return const SizedBox.shrink();

                  return Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: topPadding,
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: opacity,
                        child: ClipRect(
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                            child: Container(
                              color: _primaryBlue.withValues(alpha: 0.88),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),

              // TEMP DEBUG: remove this block together with _debugReplayLoading.
              if (_dashboardData != null)
                Positioned(
                  right: 16,
                  bottom: 112 + MediaQuery.of(context).padding.bottom,
                  child: Material(
                    elevation: 6,
                    color: AppColors.orange500,
                    borderRadius: BorderRadius.circular(24),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: _debugReplayLoading,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.replay_rounded,
                              color: Colors.white,
                              size: 18,
                            ),
                            SizedBox(width: 6),
                            Text(
                              'Replay Loading',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          bottomNavigationBar: widget.showBottomNav
              ? GradeBottomNavBar(
                  currentIndex: _selectedBottomNavIndex,
                  onTap: (index) {
                    setState(() => _selectedBottomNavIndex = index);
                    if (index == 1) {
                      context.push(RouteNames.highSchoolNotes);
                    } else if (index == 2) {
                      context.push(RouteNames.courses);
                    } else if (index == 3) {
                      context.push(RouteNames.profile);
                    }
                  },
                )
              : null,
        ),
      ),
    );
  }

  /// App Bar without back button (locked exam root dashboard)
  Widget _buildCustomAppBar(BuildContext context) {
    return GradeExamAppBar(
      title: 'Exams',
      showBackButton: false, // Back button removed per team lead requirement
      onBookmarkPressed: () {
        context.push(RouteNames.bookmarks);
      },
      onProfilePressed: () {
        context.go(RouteNames.profile);
      },
    );
  }

  /// Welcome Banner Card inside the blue header
  Widget _buildWelcomeBanner() {
    final student = _dashboardData?.student;
    String? resolvedName = student?.name.trim();
    int? resolvedGrade = student != null && student.gradeLevel > 0
        ? student.gradeLevel
        : null;
    String? resolvedStream = student?.stream.trim();

    if (resolvedName == null || resolvedName.isEmpty || resolvedGrade == null) {
      try {
        final authState = context.read<AuthBloc>().state;
        if (authState is AuthAuthenticated) {
          if (resolvedName == null || resolvedName.isEmpty) {
            resolvedName = authState.user.name.trim();
          }
          resolvedGrade ??= authState.user.gradeLevel?.numericValue;
          resolvedStream ??= authState.user.academicStream?.name;
        }
      } catch (_) {}
    }

    final name = resolvedName != null && resolvedName.isNotEmpty
        ? resolvedName
        : 'Student';
    final gradeLevel = resolvedGrade ?? 12;

    final String trackSubtitle;
    if (gradeLevel == 12 &&
        resolvedStream != null &&
        resolvedStream.isNotEmpty) {
      final streamDisplay = resolvedStream.toUpperCase() == 'SOCIAL'
          ? 'Social'
          : 'Natural';
      trackSubtitle = 'Grade 12 $streamDisplay Science';
    } else {
      trackSubtitle = 'Grade $gradeLevel';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.18),
          width: 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Welcome back, $name!',
            style: const TextStyle(
              fontFamily: AppTypography.fontFamilyPoppins,
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: Colors.white,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            trackSubtitle,
            style: TextStyle(
              fontFamily: AppTypography.fontFamilyOpenSans,
              fontSize: 12.5,
              fontWeight: FontWeight.w400,
              color: Colors.white.withValues(alpha: 0.85),
            ),
          ),
        ],
      ),
    );
  }

  /// Active Exam Card: displays the live banner exam from backend
  Widget _buildActiveExamCard(BuildContext context) {
    final banner = _dashboardData?.bannerExam;
    if (banner == null) return const SizedBox.shrink();

    final title = banner.subjectName.isNotEmpty
        ? '${banner.subjectName} ${banner.title}'
        : banner.title;
    final remainingTime = banner.formattedRemainingTime;
    final actionText = banner.action;
    final paperSubtitle = banner.subjectName.isNotEmpty
        ? 'Paper 1 • ${banner.subjectName}'
        : 'Paper 1 • National Review';
    final badge = banner.badgeText;
    final progress = banner.progressValue;
    final showProgress = banner.isInProgress && progress > 0;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _cardBorder, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Row: Icon + Title & Remaining time + Question badge
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEDD5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.bolt_rounded,
                  color: _orangeAccent,
                  size: 26,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamilyPoppins,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: _textPrimary,
                        letterSpacing: -0.2,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(
                          Icons.access_time_rounded,
                          size: 13.5,
                          color: _emeraldGreen,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            remainingTime,
                            style: const TextStyle(
                              fontFamily: AppTypography.fontFamilyOpenSans,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: _textSecondary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  badge,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamilyOpenSans,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF475569),
                  ),
                ),
              ),
            ],
          ),

          if (showProgress) ...[
            const SizedBox(height: 14),
            // Horizontal Progress Bar
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 6,
                backgroundColor: const Color(0xFFF1F5F9),
                valueColor: const AlwaysStoppedAnimation<Color>(_orangeAccent),
              ),
            ),
          ],

          const SizedBox(height: 14),

          // Footer Row: Paper Info + Action Button
          Row(
            children: [
              Expanded(
                child: Text(
                  paperSubtitle,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamilyOpenSans,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: _textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () => _openBannerExam(banner, title),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7.5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF6A00),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        actionText,
                        style: const TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.arrow_forward_rounded,
                        color: Colors.white,
                        size: 14,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String? _resolveBannerSubjectId(BannerExamInfo banner) {
    final subjects = _dashboardData?.subjects ?? const [];
    final targetName = banner.subjectName.trim().toLowerCase();
    if (targetName.isEmpty) return null;
    for (final s in subjects) {
      if (s.name.trim().toLowerCase() == targetName && s.id.isNotEmpty) {
        return s.id;
      }
    }
    return null;
  }

  Future<void> _openBannerExam(BannerExamInfo banner, String title) async {
    final resolvedSubjectId = _resolveBannerSubjectId(banner);
    final gradeLevel = _dashboardData?.student.gradeLevel;
    final extraParams =
        '${resolvedSubjectId != null ? '&subjectId=${Uri.encodeComponent(resolvedSubjectId)}' : ''}'
        '${banner.subjectName.isNotEmpty ? '&subjectName=${Uri.encodeComponent(banner.subjectName)}' : ''}'
        '${gradeLevel != null && gradeLevel > 0 ? '&gradeLevel=$gradeLevel' : ''}';

    if (banner.status?.toUpperCase() == 'SUBMITTED' &&
        banner.attemptId != null &&
        banner.attemptId!.isNotEmpty) {
      await context.push(
        '${RouteNames.nationalExamResult}'
        '?attemptId=${Uri.encodeComponent(banner.attemptId!)}'
        '&title=${Uri.encodeComponent(title)}'
        '${banner.examId != null && banner.examId!.isNotEmpty ? '&examId=${Uri.encodeComponent(banner.examId!)}' : ''}'
        '$extraParams',
      );
      if (mounted && widget.initialDashboardData == null) {
        await _loadDashboardWithCache(
          isPullToRefresh: true,
          silentRefresh: true,
        );
      }
      return;
    }

    if (banner.examId == null || banner.examId!.isEmpty) {
      AppSnackBar.showError(
        context,
        'This exam is unavailable. Please refresh and try again.',
      );
      return;
    }

    await context.push(
      '${RouteNames.nationalExamAttempt}'
      '?examId=${Uri.encodeComponent(banner.examId!)}'
      '&title=${Uri.encodeComponent(title)}'
      '$extraParams',
    );
    if (mounted && widget.initialDashboardData == null) {
      await _loadDashboardWithCache(isPullToRefresh: true, silentRefresh: true);
    }
  }

  /// Individual Subject Card matching Figma reference exactly
  Widget _buildSubjectCard(BuildContext context, _ExamSubjectItem subject) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _cardBorder, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(14),
      child: InkWell(
        onTap: () async {
          final encodedSubject = Uri.encodeComponent(subject.title);
          final encodedSubtitle = Uri.encodeComponent(
            subject.subtitle.isNotEmpty
                ? subject.subtitle
                : 'Official National University Entrance Papers',
          );
          final subjectIdParam = subject.subjectId != null
              ? '&subjectId=${subject.subjectId}'
              : '';
          final gradeLevel = _dashboardData?.student.gradeLevel;
          final gradeParam = (gradeLevel != null && gradeLevel > 0)
              ? '&gradeLevel=$gradeLevel'
              : '';
          await context.push(
            '${RouteNames.subjectExams}?subject=$encodedSubject&subtitle=$encodedSubtitle$subjectIdParam$gradeParam',
          );
          if (mounted && widget.initialDashboardData == null) {
            await _loadDashboardWithCache(
              isPullToRefresh: true,
              silentRefresh: true,
            );
          }
        },
        borderRadius: BorderRadius.circular(12),
        child: Column(
          children: [
            // Top Row: Icon + Title/Subtitle + Circular Progress
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: subject.iconBgColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(subject.icon, color: subject.iconColor, size: 23),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        subject.title,
                        style: const TextStyle(
                          fontFamily: AppTypography.fontFamilyPoppins,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: _textPrimary,
                          letterSpacing: -0.2,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subject.subtitle,
                        style: const TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          color: _textSecondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 40,
                  height: 40,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CircularProgressIndicator(
                        value: subject.progress,
                        strokeWidth: 3.5,
                        backgroundColor: const Color(0xFFF1F5F9),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          subject.progressColor,
                        ),
                        strokeCap: StrokeCap.round,
                      ),
                      Text(
                        subject.progressText,
                        style: const TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w500,
                          color: _textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // Bottom Row: Exam history badge + Question count
            Row(
              children: [
                // History Badge with blue clock icon
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: const Color(0xFFE2E8F0),
                        width: 0.7,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.history_rounded,
                          size: 13,
                          color: Color(0xFF2563EB),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            subject.historyText,
                            style: const TextStyle(
                              fontFamily: AppTypography.fontFamilyOpenSans,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF475569),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Questions Count with emerald green icon
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.quiz_outlined,
                      size: 14,
                      color: _emeraldGreen,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      subject.questionsText,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF475569),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Error state widget with retry button
  Widget _buildErrorState() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                color: AppColors.error,
                size: 28,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Failed to load Exams',
              style: const TextStyle(
                fontFamily: AppTypography.fontFamilyPoppins,
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: _textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _errorMessage ?? 'Please check your connection and try again.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontSize: 13,
                color: _textSecondary,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _loadDashboardData,
              style: ElevatedButton.styleFrom(
                backgroundColor: _primaryBlue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Try Again'),
            ),
          ],
        ),
      ),
    );
  }

  _ExamSubjectItem _fromBackendSubject(NationalExamSubjectModel model) {
    final pctInt = (model.progressPercentage > 1.0)
        ? model.progressPercentage.round()
        : (model.progressPercentage * 100).round();
    final progressVal = (model.progressPercentage > 1.0)
        ? (model.progressPercentage / 100.0).clamp(0.0, 1.0)
        : model.progressPercentage.clamp(0.0, 1.0);
    final color = model.parsedColor;

    return _ExamSubjectItem(
      subjectId: model.id,
      title: model.name,
      subtitle: model.subcategories.isNotEmpty
          ? model.subcategories
          : (model.stream == 'COMMON'
                ? 'Common Track'
                : '${model.stream} Science Track'),
      progress: progressVal,
      progressText: '$pctInt%',
      progressColor: pctInt >= 50 ? _emeraldGreen : _orangeAccent,
      icon: model.iconData,
      iconBgColor: model.iconBackgroundColor,
      iconColor: color,
      historyText: '${model.totalExams} Exam Papers Available',
      questionsText: '${model.totalQuestions} Questions',
    );
  }

  List<_ExamSubjectItem> get _displaySubjects {
    if (_dashboardData != null) {
      return _dashboardData!.subjects.map(_fromBackendSubject).toList();
    }
    return [];
  }
}

/// Helper model for subject items matching reference design
class _ExamSubjectItem {
  final String? subjectId;
  final String title;
  final String subtitle;
  final double progress;
  final String progressText;
  final Color progressColor;
  final IconData icon;
  final Color iconBgColor;
  final Color iconColor;
  final String historyText;
  final String questionsText;

  const _ExamSubjectItem({
    this.subjectId,
    required this.title,
    required this.subtitle,
    required this.progress,
    required this.progressText,
    required this.progressColor,
    required this.icon,
    required this.iconBgColor,
    required this.iconColor,
    required this.historyText,
    required this.questionsText,
  });
}
