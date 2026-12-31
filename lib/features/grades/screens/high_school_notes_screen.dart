import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/route_names.dart';
import '../../../core/storage/shared_prefs_storage.dart';
import '../../../core/storage/storage_keys.dart';
import '../../authentication/bloc/auth_bloc.dart';
import '../../authentication/models/user_model.dart';
import '../../profile/bloc/profile_bloc.dart';
import '../../profile/models/profile_model.dart';
import '../bloc/grades_bloc.dart';
import '../models/content_access.dart';
import '../models/national_exam_dashboard_model.dart';
import '../models/note_models.dart';
import '../widgets/content_access_badge.dart';

import '../widgets/grade_screen_shell.dart';
import '../widgets/notes_loading_skeleton.dart';

/// Screen presenting the Curriculum notes, study guides & cheat sheets
/// per subject and grade level, automatically tailoring content to the student's grade.
class HighSchoolNotesScreen extends StatefulWidget {
  final bool showBottomNav;

  const HighSchoolNotesScreen({super.key, this.showBottomNav = false});

  @override
  State<HighSchoolNotesScreen> createState() => _HighSchoolNotesScreenState();
}

class _HighSchoolNotesScreenState extends State<HighSchoolNotesScreen> {
  // Local cached state to ensure instant recovery during back navigation
  List<NoteSubjectItem>? _subjects;
  String? _curriculumType;
  int _studentGrade = 12;
  Map<int, String> _selectedGrades = {};

  @override
  void initState() {
    super.initState();
    _studentGrade = _resolveInitialStudentGrade();
    _selectedGrades = {};

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkCachedStorageGrade();
      try {
        final bloc = context.read<NotesBloc>();
        // Force refresh when: (a) grade mismatch with cached grade, OR
        // (b) cached subjects exist but were loaded for a different grade
        // (cachedStudentGrade is null means first load — still refresh if
        //  subjects are cached so stale cross-grade data never shows).
        final cachedGrade = bloc.cachedStudentGrade;
        final hasCachedSubjects =
            bloc.cachedSubjects != null && bloc.cachedSubjects!.isNotEmpty;
        final gradeMismatch =
            cachedGrade != null && cachedGrade != _studentGrade;
        // If subjects are cached but we don't know which grade they belong to,
        // treat it as a mismatch so we always load fresh data for the student.
        final unknownGradeCached = hasCachedSubjects && cachedGrade == null;
        final needsRefresh = gradeMismatch || unknownGradeCached;

        if (!needsRefresh && hasCachedSubjects) {
          setState(() {
            _subjects = bloc.cachedSubjects;
            _curriculumType = bloc.cachedCurriculumType;
            if (bloc.cachedStudentGrade != null) {
              _studentGrade = bloc.cachedStudentGrade!;
            }
            _selectedGrades = {};
          });
        }
        if (mounted) {
          setState(() => _subjects = null);
        }
        bloc.add(
          LoadNotesSubjects(forceRefresh: true, studentGrade: _studentGrade),
        );
      } catch (_) {
        // BlocProvider unavailable — error shown via NotesError state
      }
    });
  }

  Future<void> _checkCachedStorageGrade() async {
    try {
      final storage = SharedPrefsStorage.instanceOrNull;
      if (storage != null) {
        final rawUser = await storage.getString(StorageKeys.authUser);
        if (rawUser != null && rawUser.isNotEmpty) {
          final user = UserModel.fromJsonString(rawUser);
          final cachedGrade = _extractGradeFromEntity(user);
          if (cachedGrade != null &&
              cachedGrade > 0 &&
              cachedGrade != _studentGrade &&
              mounted) {
            setState(() {
              _studentGrade = cachedGrade;
              _subjects = null;
            });
            try {
              context.read<NotesBloc>().add(
                LoadNotesSubjects(
                  forceRefresh: true,
                  studentGrade: _studentGrade,
                ),
              );
            } catch (_) {}
          }
        }
      }
    } catch (_) {}
  }

  /// Extracts the numeric grade level from [UserModel] or [ProfileModel].
  int? _extractGradeFromEntity(dynamic entity) {
    if (entity == null) return null;
    if (entity is UserModel && entity.gradeLevel != null) {
      final val = entity.gradeLevel!.numericValue;
      if (val > 0) return val;
    }
    if (entity is ProfileModel && entity.gradeLevel != null) {
      final val = entity.gradeLevel!.numericValue;
      if (val > 0) return val;
    }
    return null;
  }

  /// Fast synchronous grade resolution from in-memory Blocs and SharedPreferences cache.
  int _resolveInitialStudentGrade() {
    // 1. Check AuthBloc in-memory state
    try {
      final authState = context.read<AuthBloc>().state;
      if (authState is AuthAuthenticated) {
        final g = _extractGradeFromEntity(authState.user);
        if (g != null) return g;
      }
    } catch (_) {}

    // 2. Check ProfileBloc in-memory state
    try {
      final profileState = context.read<ProfileBloc>().state;
      if (profileState is ProfileLoaded) {
        final g = _extractGradeFromEntity(profileState.profile);
        if (g != null) return g;
      }
    } catch (_) {}

    // 3. Default fallback
    return 12;
  }

  void _onSubjectTap(
    int index,
    NoteSubjectItem subject,
    bool isPrimary,
    int studentGrade,
    NotesBloc? bloc,
  ) {
    if (isPrimary) {
      _onOpenPrimarySubject(subject, studentGrade);
      return;
    }

    final grades = _subjectGradeOptions(
      subject,
      isPrimary: isPrimary,
      studentGrade: studentGrade,
    );
    if (grades.length <= 1) {
      if (grades.isNotEmpty) {
        _onSelectGrade(index, grades.first.name, subject, bloc);
      }
      return;
    }

    _showGradeSelectionSheet(subject, grades, index, bloc);
  }

  Future<void> _showGradeSelectionSheet(
    NoteSubjectItem subject,
    List<NoteGradeOption> grades,
    int subjectIndex,
    NotesBloc? bloc,
  ) {
    final selectedGrade = _selectedGrades[subjectIndex];

    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => Container(
        decoration: const BoxDecoration(
          color: AppColors.surfaceWhite,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.borderVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            subject.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.titleMd.copyWith(
                              fontSize: 18,
                              color: AppColors.headlineDark,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Choose the grade you want to study.',
                            style: AppTypography.bodyMd.copyWith(
                              fontSize: 12.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: const Icon(Icons.close_rounded),
                      color: AppColors.textSecondary,
                      tooltip: 'Close',
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                LayoutBuilder(
                  builder: (context, constraints) {
                    const spacing = 10.0;
                    final itemWidth = (constraints.maxWidth - spacing) / 2;

                    return Wrap(
                      spacing: spacing,
                      runSpacing: spacing,
                      children: grades.map((grade) {
                        return SizedBox(
                          width: itemWidth,
                          child: _GradeTile(
                            grade: grade,
                            isSelected: selectedGrade == grade.name,
                            onTap: () {
                              Navigator.of(sheetContext).pop();
                              _onSelectGrade(
                                subjectIndex,
                                grade.name,
                                subject,
                                bloc,
                              );
                            },
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _onSelectGrade(
    int subjectIndex,
    String gradeName,
    NoteSubjectItem subject,
    NotesBloc? bloc,
  ) {
    if (bloc != null) {
      bloc.add(SelectGradeLevel(subjectIndex, gradeName));
    }
    setState(() {
      _selectedGrades[subjectIndex] = gradeName;
    });

    // Navigate to Note Detail for the selected subject and grade
    context.push(
      '${RouteNames.noteDetail}'
      '?subject=${Uri.encodeComponent(subject.name)}'
      '&gradeLevel=${Uri.encodeComponent(gradeName)}'
      '&subjectId=${Uri.encodeComponent(subject.id)}',
    );
  }

  void _onOpenPrimarySubject(NoteSubjectItem subject, int studentGrade) {
    final gradeLabel = subject.gradeBadge ?? 'Grade $studentGrade';
    context.push(
      '${RouteNames.noteDetail}'
      '?subject=${Uri.encodeComponent(subject.name)}'
      '&gradeLevel=${Uri.encodeComponent(gradeLabel)}'
      '&subjectId=${Uri.encodeComponent(subject.id)}',
    );
  }

  String? _gradeAvailabilityText(List<NoteSubjectItem>? subjects) {
    if (subjects == null || subjects.isEmpty) return null;

    final grades = <int>{};
    for (final subject in subjects) {
      if (subject.availableGrades.isNotEmpty) {
        grades.addAll(subject.availableGrades);
      } else {
        grades.addAll(subject.grades.map((grade) => grade.gradeLevel));
      }
    }
    if (grades.isEmpty) return null;

    final sortedGrades = grades.toList()..sort();
    final label = sortedGrades.length == 1 ? 'Grade' : 'Grades';
    return 'Available for $label ${sortedGrades.join(', ')}';
  }

  Future<void> _showLockedSubjectPrompt(NoteSubjectItem subject) {
    final access = shortNoteAccess(subject.access);
    final price = access.price != null
        ? ' Unlock it for ${access.price!.toStringAsFixed(0)} ${access.currency.isNotEmpty ? access.currency : 'ETB'}.'
        : '';

    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Unlock ${subject.name}'),
        content: Text(
          'Payment is required to access this subject\'s Short Notes.$price',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              if (mounted) context.go(RouteNames.payments);
            },
            icon: const Icon(Icons.lock_open_rounded, size: 18),
            label: const Text('Unlock Subject'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.orange500,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    NotesBloc? bloc;
    try {
      bloc = context.read<NotesBloc>();
    } catch (_) {
      bloc = null;
    }

    final currentGrade = (bloc?.state is NotesSubjectsLoaded)
        ? ((bloc!.state as NotesSubjectsLoaded).studentGrade ?? _studentGrade)
        : (bloc?.cachedStudentGrade ?? _studentGrade);
    final isPrimary = currentGrade <= 8;

    final currentCurriculum = (bloc?.state is NotesSubjectsLoaded)
        ? (bloc!.state as NotesSubjectsLoaded).curriculumType
        : (bloc?.cachedCurriculumType ?? _curriculumType);
    // Use isPrimary (derived from the already-resolved currentGrade) as the
    // source of truth for the curriculum title so it is correct even before
    // the API responds — avoids briefly showing "High School Curriculum" for
    // primary grade students.
    final curriculumTitle =
        currentCurriculum ??
        (isPrimary ? 'Primary School Curriculum' : 'High School Curriculum');

    return Scaffold(
      extendBody: true,
      backgroundColor: AppColors.surfaceApp,
      body: SafeArea(
        top: false,
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 108),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                color: AppColors.brandPrimary,
                child: SafeArea(
                  bottom: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const GradeExamAppBar(
                        title: 'Notes',
                        showBackButton: false,
                        actions: [],
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Your study resources, organized by subject.',
                              style: AppTypography.titleMd.copyWith(
                                fontSize: 15,
                                color: Colors.white,
                                letterSpacing: -0.1,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Explore concise notes and study guides designed to help you learn smarter.',
                              style: AppTypography.bodyMd.copyWith(
                                fontSize: 12,
                                height: 1.35,
                                color: Colors.white.withValues(alpha: 0.86),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (bloc != null)
                      BlocConsumer<NotesBloc, NotesState>(
                        listener: (context, state) {
                          if (state is NotesSubjectsLoaded) {
                            setState(() {
                              _subjects = state.subjects;
                              _curriculumType = state.curriculumType;
                              if (state.studentGrade != null) {
                                _studentGrade = state.studentGrade!;
                              }
                            });
                          }
                        },
                        builder: (context, state) {
                          final displaySubjects = (state is NotesSubjectsLoaded)
                              ? state.subjects
                              : _subjects;

                          final subjectCount = displaySubjects?.length ?? 0;
                          final subjectCountText = subjectCount > 0
                              ? '$subjectCount Subjects'
                              : (displaySubjects != null ? '0 Subjects' : '');
                          final gradeAvailability = _gradeAvailabilityText(
                            displaySubjects,
                          );

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Section title & subject counter row
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Flexible(
                                    child: Text(
                                      curriculumTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.titleMd.copyWith(
                                        fontSize: 18,
                                        height: 24 / 18,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textPrimary,
                                        letterSpacing: -0.2,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    subjectCountText,
                                    style: AppTypography.labelMdMedium.copyWith(
                                      fontSize: 12.5,
                                      color: AppColors.brandBlue,
                                    ),
                                  ),
                                ],
                              ),
                              if (gradeAvailability != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  gradeAvailability,
                                  style: AppTypography.bodyMd.copyWith(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 14),

                              if (displaySubjects != null &&
                                  displaySubjects.isNotEmpty)
                                _buildSubjectList(
                                  displaySubjects,
                                  bloc,
                                  isPrimary,
                                  currentGrade,
                                )
                              else if (state is NotesLoading)
                                const NotesLoadingSkeleton(itemCount: 4)
                              else if (state is NotesLocked)
                                _buildSubjectsError(
                                  context,
                                  state.message,
                                  bloc,
                                )
                              else if (state is NotesError)
                                _buildSubjectsError(
                                  context,
                                  state.message,
                                  bloc,
                                )
                              else if (displaySubjects != null &&
                                  displaySubjects.isEmpty)
                                _buildEmptySubjectsState(context, bloc)
                              else
                                const NotesLoadingSkeleton(itemCount: 4),
                            ],
                          );
                        },
                      )
                    else if (_subjects != null) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Flexible(
                            child: Text(
                              curriculumTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.titleMd.copyWith(
                                fontSize: 18,
                                height: 24 / 18,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${_subjects!.length} Subjects',
                            style: AppTypography.labelMdMedium.copyWith(
                              fontSize: 12.5,
                              color: AppColors.brandBlue,
                            ),
                          ),
                        ],
                      ),
                      if (_gradeAvailabilityText(_subjects) != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          _gradeAvailabilityText(_subjects)!,
                          style: AppTypography.bodyMd.copyWith(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      _buildSubjectList(
                        _subjects!,
                        null,
                        isPrimary,
                        currentGrade,
                      ),
                    ] else
                      const NotesLoadingSkeleton(itemCount: 4),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: widget.showBottomNav
          ? const GradeBottomNavBar(currentIndex: 1)
          : null,
    );
  }

  Widget _buildSubjectsError(
    BuildContext context,
    String message,
    NotesBloc? bloc,
  ) {
    final clean = message.replaceFirst('Exception: ', '');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.borderVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.cloud_off_rounded,
            size: 36,
            color: Color(0xFF94A3B8),
          ),
          const SizedBox(height: 10),
          const Text(
            'Unable to load notes subjects',
            style: TextStyle(
              fontFamily: AppTypography.fontFamilyPoppins,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.headlineDark,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            clean,
            style: const TextStyle(
              fontFamily: AppTypography.fontFamilyOpenSans,
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: () => bloc?.add(
              LoadNotesSubjects(
                forceRefresh: true,
                studentGrade: _studentGrade,
              ),
            ),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Retry'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.orange500,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptySubjectsState(BuildContext context, NotesBloc? bloc) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.borderVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.menu_book_outlined,
            size: 36,
            color: Color(0xFF94A3B8),
          ),
          const SizedBox(height: 10),
          const Text(
            'No short notes are available yet',
            style: TextStyle(
              fontFamily: AppTypography.fontFamilyPoppins,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.headlineDark,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          const Text(
            'Check back later for study guides and cheat sheets.',
            style: TextStyle(
              fontFamily: AppTypography.fontFamilyOpenSans,
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          TextButton.icon(
            onPressed: () => bloc?.add(
              LoadNotesSubjects(
                forceRefresh: true,
                studentGrade: _studentGrade,
              ),
            ),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Refresh'),
          ),
        ],
      ),
    );
  }

  Widget _buildSubjectList(
    List<NoteSubjectItem> subjects,
    NotesBloc? bloc,
    bool isPrimary,
    int currentGrade,
  ) {
    return ListView.separated(
      itemCount: subjects.length,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final subject = subjects[index];

        return _SubjectCard(
          subject: subject,
          isPrimary: isPrimary,
          studentGrade: currentGrade,
          onOpen: () =>
              _onSubjectTap(index, subject, isPrimary, currentGrade, bloc),
          onLockedTap: () => _showLockedSubjectPrompt(subject),
        );
      },
    );
  }
}

/// Typedef alias for alternative import references
typedef GradeNotesScreen = HighSchoolNotesScreen;

List<NoteGradeOption> _subjectGradeOptions(
  NoteSubjectItem subject, {
  required bool isPrimary,
  required int studentGrade,
}) {
  if (subject.grades.isNotEmpty) return subject.grades;
  if (isPrimary) {
    return [
      NoteGradeOption(
        name: 'Grade $studentGrade',
        chapters: subject.totalChapters > 0
            ? '${subject.totalChapters} Chapters'
            : '',
        gradeLevel: studentGrade,
      ),
    ];
  }
  return subject.availableGrades
      .map(
        (g) => NoteGradeOption(name: 'Grade $g', chapters: '', gradeLevel: g),
      )
      .toList();
}

class _SubjectCard extends StatelessWidget {
  final NoteSubjectItem subject;
  final bool isPrimary;
  final int studentGrade;
  final VoidCallback onOpen;
  final VoidCallback onLockedTap;

  const _SubjectCard({
    required this.subject,
    this.isPrimary = false,
    this.studentGrade = 12,
    required this.onOpen,
    required this.onLockedTap,
  });

  @override
  Widget build(BuildContext context) {
    final access = shortNoteAccess(subject.access);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceWhite,
        borderRadius: AppRadius.rounded2Xl,
        border: Border.all(
          color: AppColors.borderVariant.withValues(alpha: 0.85),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              borderRadius: AppRadius.roundedXl,
              onTap: !access.canViewFullContent ? onLockedTap : onOpen,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _buildIcon(subject),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Text(
                                subject.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.titleMd.copyWith(
                                  fontSize: 14.5,
                                  height: 20 / 14.5,
                                  color: AppColors.textPrimary,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            ContentAccessBadge(access: access, compact: true),
                          ],
                        ),
                        if (isPrimary) ...[
                          AppSpacing.vGap1,
                          Text(
                            subject.gradeBadge ?? 'Grade $studentGrade',
                            style: AppTypography.bodyMd.copyWith(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIcon(NoteSubjectItem subject) {
    if (subject.name.trim().isNotEmpty) {
      final nationalSubject = _nationalExamSubjectFor(subject);
      return Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: nationalSubject.iconBackgroundColor,
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.center,
        child: Icon(
          nationalSubject.iconData,
          color: nationalSubject.parsedColor,
          size: 23,
        ),
      );
    }

    Color bgColor;
    Color iconColor;
    Widget iconWidget;

    final normName = subject.name.toLowerCase();
    if (normName.contains('math') || normName.contains('ሒሳብ')) {
      bgColor = const Color(0xFFFFDBCA);
      iconColor = const Color(0xFF341100);
      iconWidget = Text(
        'Σ',
        style: TextStyle(
          fontFamily: AppTypography.fontFamilyOpenSans,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: iconColor,
        ),
      );
    } else if (normName.contains('physic')) {
      bgColor = const Color(0xFFDBE9FF);
      iconColor = const Color(0xFF1A56DB);
      iconWidget = Icon(
        Icons.offline_bolt_outlined,
        color: iconColor,
        size: 24,
      );
    } else if (normName.contains('chem')) {
      bgColor = const Color(0xFF6BFF8F);
      iconColor = const Color(0xFF003914);
      iconWidget = Icon(Icons.science_outlined, color: iconColor, size: 24);
    } else if (normName.contains('bio')) {
      bgColor = const Color(0xFFE8ECEF);
      iconColor = const Color(0xFF9D4300);
      iconWidget = Icon(Icons.psychology_outlined, color: iconColor, size: 24);
    } else if (normName.contains('eng')) {
      bgColor = const Color(0xFFDBE9FF);
      iconColor = const Color(0xFF1A56DB);
      iconWidget = Icon(Icons.menu_book_rounded, color: iconColor, size: 24);
    } else if (normName.contains('civic') || normName.contains('ethic')) {
      bgColor = const Color(0xFFE0C0B1);
      iconColor = const Color(0xFF584237);
      iconWidget = Icon(Icons.balance_rounded, color: iconColor, size: 24);
    } else {
      bgColor = subject.iconBgColor;
      iconColor = subject.iconColor;
      iconWidget = subject.isSymbol
          ? Text(
              subject.symbol ?? 'Σ',
              style: TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: iconColor,
              ),
            )
          : Icon(Icons.menu_book_rounded, color: iconColor, size: 24);
    }

    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: iconWidget,
    );
  }

  NationalExamSubjectModel _nationalExamSubjectFor(NoteSubjectItem subject) {
    final name = subject.name.toLowerCase();
    final (iconKey, hexColor) = name.contains('math')
        ? ('calculator', '#3B82F6')
        : name.contains('physic')
        ? ('bolt', '#F59E0B')
        : name.contains('chem')
        ? ('chemistry', '#10B981')
        : name.contains('bio')
        ? ('biology', '#8B5CF6')
        : name.contains('eng')
        ? ('book', '#EC4899')
        : name.contains('civic') || name.contains('ethic')
        ? ('shield', '#06B6D4')
        : ('book', '#3B82F6');

    // Reuse National Exams' model mapping and visual color treatment.
    return NationalExamSubjectModel.fromJson({
      'name': subject.name,
      'icon': iconKey,
      'color': hexColor,
    });
  }
}

class _GradeTile extends StatelessWidget {
  final NoteGradeOption grade;
  final bool isSelected;
  final VoidCallback onTap;

  const _GradeTile({
    required this.grade,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = isSelected ? AppColors.orange50 : AppColors.surfaceWhite;
    final titleColor = isSelected
        ? AppColors.buttonTextBrown
        : AppColors.headlineDark;
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.roundedXl,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: AppRadius.roundedXl,
          border: Border.all(
            color: isSelected ? AppColors.orange500 : AppColors.borderVariant,
            width: isSelected ? 1.3 : 1,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                grade.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.labelMd.copyWith(
                  fontSize: 11.5,
                  color: titleColor,
                ),
              ),
            ),
            if (isSelected) ...[
              const SizedBox(width: 6),
              const Icon(
                Icons.check_rounded,
                size: 17,
                color: AppColors.orange900,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
