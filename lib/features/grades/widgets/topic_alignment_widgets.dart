import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/route_names.dart';
import '../../../core/widgets/app_error_state.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../models/content_access.dart';
import '../models/curriculum_topic.dart';
import '../models/topic_alignment_models.dart';
import '../services/topic_alignment_service.dart';
import 'content_access_badge.dart';

/// Starts a custom topic-filtered exam via `POST /student/custom-exams/start`
/// when explicitly chosen by the student, then opens [NationalExamAttemptScreen].
///
/// Handles locked paid content (`CustomExamLockedException`) via [showPurchasePrompt]
/// and empty filter results (`CustomExamEmptyException`) without bypassing access rules.
Future<void> startAndOpenCustomTopicExam(
  BuildContext context, {
  required TopicAlignmentService service,
  required String subjectId,
  required String subjectName,
  String? topicId,
  String? topicName,
  int? gradeLevel,
  int? year,
  List<int>? years,
  int? limit,
  bool shuffle = false,
  int? durationMinutes,
}) async {
  final hasYear = year != null || (years != null && years.isNotEmpty);
  if (subjectId.trim().isEmpty ||
      ((topicId == null || topicId.trim().isEmpty) && !hasYear)) {
    AppSnackBar.showError(
      context,
      'Subject and topic details are required to start topic practice.',
    );
    return;
  }

  try {
    final attempt = await service.startCustomTopicExam(
      subjectId: subjectId,
      topicId: topicId,
      year: year,
      years: years,
      gradeLevel: gradeLevel,
      limit: limit,
      shuffle: shuffle,
      durationMinutes: durationMinutes,
    );
    if (!context.mounted) return;

    if (attempt.questions.isEmpty) {
      AppSnackBar.showError(
        context,
        'No practice questions are available for this topic yet.',
      );
      return;
    }

    final displayTitle = (attempt.title != null && attempt.title!.isNotEmpty)
        ? attempt.title!
        : [
            if (subjectName.isNotEmpty) subjectName,
            if (topicName != null && topicName.isNotEmpty) topicName,
          ].join(' · ');

    await context.push(
      '${RouteNames.nationalExamAttempt}'
      '?examId=${Uri.encodeComponent(attempt.examId)}'
      '&title=${Uri.encodeComponent(displayTitle.isNotEmpty ? displayTitle : 'Topic Practice')}'
      '&custom=true'
      '&subjectId=${Uri.encodeComponent(subjectId)}'
      '&subjectName=${Uri.encodeComponent(subjectName)}'
      '${gradeLevel != null ? '&gradeLevel=$gradeLevel' : ''}',
      extra: {
        'attempt': attempt,
        'isCustomExam': true,
        'subjectId': subjectId,
        'subjectName': subjectName,
        'gradeLevel': ?gradeLevel,
      },
    );
  } on CustomExamLockedException catch (e) {
    if (!context.mounted) return;
    await showPurchasePrompt(
      context,
      contentTitle: (topicName != null && topicName.isNotEmpty)
          ? '$subjectName • $topicName'
          : subjectName,
      access: const ContentAccess(state: ContentAccessState.locked),
    );
    if (context.mounted && e.message.isNotEmpty) {
      AppSnackBar.showError(
        context,
        AppErrorState.friendlyMessage(e, fallbackMessage: e.message),
      );
    }
  } on CustomExamEmptyException catch (e) {
    if (!context.mounted) return;
    AppSnackBar.showError(
      context,
      AppErrorState.friendlyMessage(
        e,
        fallbackMessage: 'No practice questions match the selected filters.',
      ),
    );
  } catch (e) {
    if (!context.mounted) return;
    AppSnackBar.showError(
      context,
      AppErrorState.friendlyMessage(
        e,
        fallbackMessage: 'Unable to start topic practice exam. Please try again.',
      ),
    );
  }
}

/// Interactive button card to explicitly start a topic-aligned practice exam via
/// `POST /student/custom-exams/start` from a Short Note or Topic-filtered Notes view.
class CustomTopicExamPracticeCard extends StatefulWidget {
  final TopicAlignmentService service;
  final String subjectId;
  final String subjectName;
  final String topicId;
  final String topicName;
  final int? gradeLevel;
  final int? year;

  const CustomTopicExamPracticeCard({
    super.key,
    required this.service,
    required this.subjectId,
    required this.subjectName,
    required this.topicId,
    this.topicName = '',
    this.gradeLevel,
    this.year,
  });

  @override
  State<CustomTopicExamPracticeCard> createState() =>
      _CustomTopicExamPracticeCardState();
}

class _CustomTopicExamPracticeCardState
    extends State<CustomTopicExamPracticeCard> {
  bool _starting = false;

  Future<void> _onStartPressed() async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      await startAndOpenCustomTopicExam(
        context,
        service: widget.service,
        subjectId: widget.subjectId,
        subjectName: widget.subjectName,
        topicId: widget.topicId,
        topicName: widget.topicName,
        gradeLevel: widget.gradeLevel,
        year: widget.year,
      );
    } finally {
      if (mounted) {
        setState(() => _starting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.subjectId.trim().isEmpty || widget.topicId.trim().isEmpty) {
      return const SizedBox.shrink();
    }

    final metaParts = <String>[
      if (widget.subjectName.isNotEmpty) widget.subjectName,
      if (widget.topicName.isNotEmpty) widget.topicName,
      if (widget.gradeLevel != null) 'Grade ${widget.gradeLevel}',
      if (widget.year != null) '${widget.year}',
    ];

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFED7AA)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: const Color(0xFFFFEDE4),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.play_lesson_rounded,
              size: 19,
              color: AppColors.orange500,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Practice Topic Questions',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamilyPoppins,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.headlineDark,
                  ),
                ),
                if (metaParts.isNotEmpty)
                  Text(
                    metaParts.join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamilyOpenSans,
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: _starting ? null : _onStartPressed,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.orange500,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            child: _starting
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text(
                    'Start Exam',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamilyOpenSans,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Navigates to a recommended Short Note (direct chapter lesson when [note.chapterId]
/// is present, otherwise the subject note list filtered by [note.topicId]).
Future<void> openRecommendedShortNote(
  BuildContext context,
  RecommendedShortNoteItem note, {
  String? fallbackSubjectId,
  String? fallbackSubjectName,
  String? fallbackGradeLabel,
  String? fallbackTopicId,
  String? fallbackTopicName,
  Future<void> Function()? onBeforeNavigate,
  VoidCallback? onAfterReturn,
}) async {
  if (note.access.requiresPurchase) {
    await showPurchasePrompt(
      context,
      contentTitle: note.title,
      access: shortNoteAccess(note.access),
    );
    return;
  }

  if (onBeforeNavigate != null) {
    await onBeforeNavigate();
  }
  if (!context.mounted) return;

  final subjectName =
      (note.subjectName != null && note.subjectName!.isNotEmpty)
      ? note.subjectName!
      : (fallbackSubjectName ?? '');
  final subjectId = (note.subjectId != null && note.subjectId!.isNotEmpty)
      ? note.subjectId!
      : (fallbackSubjectId ?? '');
  final gradeLabel = note.gradeLevel != null
      ? 'Grade ${note.gradeLevel}'
      : (fallbackGradeLabel ?? '');
  final topicId = (note.topicId != null && note.topicId!.isNotEmpty)
      ? note.topicId!
      : (fallbackTopicId ?? '');
  final topicName = (note.topicName != null && note.topicName!.isNotEmpty)
      ? note.topicName!
      : (fallbackTopicName ?? '');

  if (note.chapterId.isNotEmpty) {
    await context.push(
      '${RouteNames.lessonDetail}'
      '?subject=${Uri.encodeComponent(subjectName)}'
      '&subjectId=${Uri.encodeComponent(subjectId)}'
      '&gradeLevel=${Uri.encodeComponent(gradeLabel)}'
      '&chapterTitle=${Uri.encodeComponent(note.title)}'
      '&chapterNumber=${Uri.encodeComponent(note.chapterNumber)}'
      '&chapterId=${Uri.encodeComponent(note.chapterId)}'
      '&topicId=${Uri.encodeComponent(topicId)}'
      '&topicName=${Uri.encodeComponent(topicName)}'
      '${note.year != null ? '&year=${note.year}' : ''}',
    );
  } else if (subjectId.isNotEmpty || subjectName.isNotEmpty) {
    await context.push(
      '${RouteNames.noteDetail}'
      '?subject=${Uri.encodeComponent(subjectName)}'
      '&gradeLevel=${Uri.encodeComponent(gradeLabel)}'
      '&subjectId=${Uri.encodeComponent(subjectId)}'
      '&topicId=${Uri.encodeComponent(topicId)}'
      '&topicName=${Uri.encodeComponent(topicName)}'
      '${note.year != null ? '&year=${note.year}' : ''}',
    );
  }

  onAfterReturn?.call();
}

/// Active filter summary bar displayed when topic, year, or grade filters are applied.
class ActiveFilterChipsBar extends StatelessWidget {
  final String? topicName;
  final int? year;
  final List<int>? years;
  final int? gradeLevel;
  final VoidCallback? onClearTopic;
  final VoidCallback? onClearYear;
  final ValueChanged<int>? onClearSpecificYear;
  final VoidCallback? onClearGrade;
  final VoidCallback onClearAll;

  const ActiveFilterChipsBar({
    super.key,
    this.topicName,
    this.year,
    this.years,
    this.gradeLevel,
    this.onClearTopic,
    this.onClearYear,
    this.onClearSpecificYear,
    this.onClearGrade,
    required this.onClearAll,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveYears = (years != null && years!.isNotEmpty)
        ? years!
        : (year != null ? <int>[year!] : const <int>[]);
    final hasAny =
        (topicName != null && topicName!.isNotEmpty) ||
        effectiveYears.isNotEmpty ||
        gradeLevel != null;
    if (!hasAny) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (topicName != null && topicName!.isNotEmpty)
            _FilterBadgeChip(
              label: 'Topic: $topicName',
              onRemove: onClearTopic,
            ),
          for (final y in effectiveYears)
            _FilterBadgeChip(
              label: 'Year: $y',
              onRemove: onClearSpecificYear != null
                  ? () => onClearSpecificYear!(y)
                  : onClearYear,
            ),
          if (gradeLevel != null)
            _FilterBadgeChip(
              label: 'Grade $gradeLevel',
              onRemove: onClearGrade,
            ),
          InkWell(
            onTap: onClearAll,
            borderRadius: BorderRadius.circular(12),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              child: Text(
                'Clear all',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamilyOpenSans,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.orange900,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterBadgeChip extends StatelessWidget {
  final String label;
  final VoidCallback? onRemove;

  const _FilterBadgeChip({required this.label, this.onRemove});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEDE4),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.orange500.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontFamily: AppTypography.fontFamilyOpenSans,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.orange900,
            ),
          ),
          if (onRemove != null) ...[
            const SizedBox(width: 4),
            GestureDetector(
              onTap: onRemove,
              child: const Icon(
                Icons.close_rounded,
                size: 13,
                color: AppColors.orange900,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Filter result returned from [showMultiCriteriaFilterSheet].
class TopicFilterSelection {
  final String? topicId;
  final String? topicName;
  final int? year;
  final List<int> years;
  final int? gradeLevel;
  final int? limit;
  final bool shuffle;

  const TopicFilterSelection({
    this.topicId,
    this.topicName,
    this.year,
    this.years = const [],
    this.gradeLevel,
    this.limit,
    this.shuffle = false,
  });
}

/// Opens a clean modal bottom sheet allowing filtering by Curriculum Topic,
/// Exam Year(s), and Grade Level (using only options returned by backend).
Future<TopicFilterSelection?> showMultiCriteriaFilterSheet(
  BuildContext context, {
  required List<CurriculumTopic> topics,
  required List<int> years,
  required List<int> grades,
  String? selectedTopicId,
  int? selectedYear,
  List<int>? selectedYears,
  int? selectedGradeLevel,
  int? selectedLimit,
  bool shuffle = false,
  bool allowMultipleYears = false,
  bool showCustomExamOptions = false,
  bool showGrades = true,
  bool showYears = true,
}) {
  return showModalBottomSheet<TopicFilterSelection>(
    context: context,
    backgroundColor: Colors.white,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetCtx) {
      String? topicId = selectedTopicId;
      String? topicName;
      if (topicId != null) {
        for (final t in topics) {
          if (t.id == topicId) {
            topicName = t.name;
            break;
          }
        }
      }
      final pickedYears = <int>{
        if (selectedYears != null && selectedYears.isNotEmpty)
          ...selectedYears
        else
          ?selectedYear,
      };
      int? grade = selectedGradeLevel;
      int? limit = selectedLimit;
      bool shouldShuffle = shuffle;

      return StatefulBuilder(
        builder: (ctx, setSheetState) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Filter Content',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamilyPoppins,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.headlineDark,
                          ).responsive(ctx),
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.of(sheetCtx).pop(
                              const TopicFilterSelection(),
                            );
                          },
                          child: Text(
                            'Reset',
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamilyOpenSans,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.orange900,
                            ).responsive(ctx),
                          ),
                        ),
                      ],
                    ),
                    if (showGrades && grades.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Grade Level',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                        ).responsive(ctx),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: grades.map((g) {
                          final selected = grade == g;
                          return ChoiceChip(
                            label: Text('Grade $g'),
                            selected: selected,
                            selectedColor: const Color(0xFFFFDBCA),
                            labelStyle: TextStyle(
                              fontFamily: AppTypography.fontFamilyOpenSans,
                              fontSize: 12,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: selected
                                  ? AppColors.buttonTextBrown
                                  : AppColors.headlineDark,
                            ).responsive(ctx),
                            onSelected: (val) {
                              setSheetState(() {
                                grade = val ? g : null;
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ],
                    if (showYears && years.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(
                        allowMultipleYears
                            ? 'Exam Years (Select one or more)'
                            : 'Exam Year',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                        ).responsive(ctx),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            label: const Text('All Years'),
                            selected: pickedYears.isEmpty,
                            selectedColor: const Color(0xFFFFDBCA),
                            labelStyle: TextStyle(
                              fontFamily: AppTypography.fontFamilyOpenSans,
                              fontSize: 12,
                              fontWeight: pickedYears.isEmpty
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: pickedYears.isEmpty
                                  ? AppColors.buttonTextBrown
                                  : AppColors.headlineDark,
                            ).responsive(ctx),
                            onSelected: (_) {
                              setSheetState(() {
                                pickedYears.clear();
                              });
                            },
                          ),
                          ...years.map((y) {
                            final selected = pickedYears.contains(y);
                            return ChoiceChip(
                              label: Text('$y'),
                              selected: selected,
                              selectedColor: const Color(0xFFFFDBCA),
                              labelStyle: TextStyle(
                                fontFamily: AppTypography.fontFamilyOpenSans,
                                fontSize: 12,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: selected
                                    ? AppColors.buttonTextBrown
                                    : AppColors.headlineDark,
                              ).responsive(ctx),
                              onSelected: (val) {
                                setSheetState(() {
                                  if (allowMultipleYears) {
                                    if (val) {
                                      pickedYears.add(y);
                                    } else {
                                      pickedYears.remove(y);
                                    }
                                  } else {
                                    pickedYears
                                      ..clear()
                                      ..addAll(val ? <int>[y] : const <int>[]);
                                  }
                                });
                              },
                            );
                          }),
                        ],
                      ),
                    ],
                    const SizedBox(height: 14),
                    Text(
                      'Curriculum Topic',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ).responsive(ctx),
                    ),
                    const SizedBox(height: 8),
                    if (topics.isEmpty)
                      Text(
                        'No curriculum topics available for this selection.',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ).responsive(ctx),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: topics.map((t) {
                          final selected =
                              topicId != null && t.id == topicId;
                          final label =
                              (t.questionCount != null && t.questionCount! > 0)
                              ? '${t.name} (${t.questionCount})'
                              : t.name;
                          return ChoiceChip(
                            label: Text(label),
                            selected: selected,
                            selectedColor: const Color(0xFFFFDBCA),
                            labelStyle: TextStyle(
                              fontFamily: AppTypography.fontFamilyOpenSans,
                              fontSize: 12,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: selected
                                  ? AppColors.buttonTextBrown
                                  : AppColors.headlineDark,
                            ).responsive(ctx),
                            onSelected: (val) {
                              setSheetState(() {
                                if (val) {
                                  topicId = t.id;
                                  topicName = t.name;
                                } else {
                                  topicId = null;
                                  topicName = null;
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    if (showCustomExamOptions) ...[
                      const SizedBox(height: 14),
                      Text(
                        'Custom Exam Question Limit',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                        ).responsive(ctx),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: const <int?>[null, 10, 20, 30, 50].map((val) {
                          final selected = limit == val;
                          return ChoiceChip(
                            label: Text(
                              val == null
                                  ? 'Up to 10 questions'
                                  : 'Up to $val questions',
                            ),
                            selected: selected,
                            selectedColor: const Color(0xFFFFDBCA),
                            labelStyle: TextStyle(
                              fontFamily: AppTypography.fontFamilyOpenSans,
                              fontSize: 12,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: selected
                                  ? AppColors.buttonTextBrown
                                  : AppColors.headlineDark,
                            ).responsive(ctx),
                            onSelected: (_) {
                              setSheetState(() => limit = val);
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 6),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        activeTrackColor: AppColors.orange500,
                        title: Text(
                          'Shuffle Questions',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamilyOpenSans,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.headlineDark,
                          ).responsive(ctx),
                        ),
                        value: shouldShuffle,
                        onChanged: (v) {
                          setSheetState(() => shouldShuffle = v);
                        },
                      ),
                    ],
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: ElevatedButton(
                        onPressed: () {
                          final sortedYears = pickedYears.toList()..sort();
                          Navigator.of(sheetCtx).pop(
                            TopicFilterSelection(
                              topicId: topicId,
                              topicName: topicName,
                              year: sortedYears.length == 1
                                  ? sortedYears.first
                                  : null,
                              years: sortedYears,
                              gradeLevel: grade,
                              limit: limit,
                              shuffle: shouldShuffle,
                            ),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.orange500,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(22),
                          ),
                        ),
                        child: Text(
                          'Apply Filters',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamilyOpenSans,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ).responsive(ctx),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

/// Embedded widget shown inside [NationalExamAttemptScreen] to connect the active
/// exam question's [topicId] to relevant Short Notes via
/// `GET /short-notes/recommendations?topicId=...`.
///
/// Preserves the student's current exam position via [onBeforeNavigate] and
/// [onAfterReturn], and discards stale async responses if the student moves
/// to another question before the fetch finishes.
class ExamQuestionRelatedNotesCard extends StatefulWidget {
  final String? topicId;
  final String? topicName;
  final String? subjectId;
  final String? subjectName;
  final int? gradeLevel;
  final TopicAlignmentService service;
  final Future<void> Function()? onBeforeNavigate;
  final VoidCallback? onAfterReturn;

  const ExamQuestionRelatedNotesCard({
    super.key,
    required this.topicId,
    this.topicName,
    this.subjectId,
    this.subjectName,
    this.gradeLevel,
    required this.service,
    this.onBeforeNavigate,
    this.onAfterReturn,
  });

  @override
  State<ExamQuestionRelatedNotesCard> createState() =>
      _ExamQuestionRelatedNotesCardState();
}

class _ExamQuestionRelatedNotesCardState
    extends State<ExamQuestionRelatedNotesCard> {
  int _requestId = 0;
  bool _loading = false;
  ShortNotesRecommendationsResponse? _response;
  String? _loadedTopicId;

  @override
  void initState() {
    super.initState();
    _loadIfNeeded();
  }

  @override
  void didUpdateWidget(covariant ExamQuestionRelatedNotesCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.topicId != widget.topicId ||
        oldWidget.subjectId != widget.subjectId ||
        oldWidget.gradeLevel != widget.gradeLevel) {
      _loadIfNeeded();
    }
  }

  Future<void> _loadIfNeeded() async {
    final topicId = widget.topicId?.trim() ?? '';
    if (topicId.isEmpty) {
      setState(() {
        _loading = false;
        _response = null;
        _loadedTopicId = null;
      });
      return;
    }

    final reqId = ++_requestId;
    setState(() {
      _loading = true;
      if (_loadedTopicId != topicId) {
        _response = null;
      }
    });

    try {
      final res = await widget.service.getRelatedShortNotesForExam(
        topicId: topicId,
        subjectId: widget.subjectId,
        subjectName: widget.subjectName,
        gradeLevel: widget.gradeLevel,
      );
      if (!mounted || reqId != _requestId) return;
      setState(() {
        _response = res;
        _loadedTopicId = topicId;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || reqId != _requestId) return;
      setState(() {
        _loading = false;
        _response = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final topicId = widget.topicId?.trim() ?? '';
    final effectiveTopicName =
        (widget.topicName != null && widget.topicName!.trim().isNotEmpty)
        ? widget.topicName!.trim()
        : (_response?.topic?.name ?? '');

    if (topicId.isEmpty && effectiveTopicName.isEmpty) {
      return const SizedBox.shrink();
    }

    final notes = (topicId.isNotEmpty && _loadedTopicId == topicId)
        ? (_response?.notes ?? const <RecommendedShortNoteItem>[])
        : const <RecommendedShortNoteItem>[];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: AppElevation.cardLow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.menu_book_rounded,
                size: 16,
                color: AppColors.orange500,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  effectiveTopicName.isNotEmpty
                      ? 'Topic: $effectiveTopicName'
                      : 'Related Short Notes',
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamilyPoppins,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.headlineDark,
                  ),
                ),
              ),
              if (_loading)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.orange500,
                  ),
                ),
            ],
          ),
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (int i = 0; i < notes.length; i++) ...[
              if (i > 0) const SizedBox(height: 6),
              _RecommendedShortNoteTile(
                note: notes[i],
                onTap: () => openRecommendedShortNote(
                  context,
                  notes[i],
                  fallbackSubjectId: widget.subjectId,
                  fallbackSubjectName: widget.subjectName,
                  fallbackGradeLabel: widget.gradeLevel != null
                      ? 'Grade ${widget.gradeLevel}'
                      : null,
                  fallbackTopicId: topicId,
                  fallbackTopicName: effectiveTopicName,
                  onBeforeNavigate: widget.onBeforeNavigate,
                  onAfterReturn: widget.onAfterReturn,
                ),
              ),
            ],
          ] else if (!_loading) ...[
            const SizedBox(height: 6),
            const Text(
              'No related short notes found for this topic yet.',
              style: TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RecommendedShortNoteTile extends StatelessWidget {
  final RecommendedShortNoteItem note;
  final VoidCallback onTap;

  const _RecommendedShortNoteTile({
    required this.note,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final subtitleParts = <String>[
      if (note.chapterNumber.isNotEmpty) 'Chapter ${note.chapterNumber}',
      if (note.gradeLevel != null) 'Grade ${note.gradeLevel}',
      if (note.pageCount.isNotEmpty) note.pageCount,
    ];

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF7ED),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFFED7AA)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    note.title,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamilyOpenSans,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.headlineDark,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitleParts.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitleParts.join(' • '),
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (note.access.requiresPurchase || note.access.isPreview)
              ContentAccessBadge(
                access: shortNoteAccess(note.access),
                compact: true,
              )
            else ...[
              const Text(
                'Study',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamilyOpenSans,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.orange900,
                ),
              ),
              const SizedBox(width: 2),
              const Icon(
                Icons.arrow_forward_ios_rounded,
                size: 11,
                color: AppColors.orange900,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Opens a bottom sheet showing Short Notes aligned with [topicId] via
/// `GET /short-notes/recommendations?topicId=...` and Short Notes fallback
/// endpoints. Used from Exam Results and Question Review cards.
Future<void> showRelatedShortNotesSheet(
  BuildContext context, {
  required String topicId,
  String? topicName,
  String? subjectId,
  String? subjectName,
  int? gradeLevel,
  required TopicAlignmentService service,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetCtx) {
      return FutureBuilder<ShortNotesRecommendationsResponse>(
        future: service.getRelatedShortNotesForExam(
          topicId: topicId,
          subjectId: subjectId,
          subjectName: subjectName,
          gradeLevel: gradeLevel,
        ),
        builder: (ctx, snapshot) {
          final notes = snapshot.data?.notes ?? const [];
          final resolvedTopicName =
              (topicName != null && topicName.isNotEmpty)
              ? topicName
              : (snapshot.data?.topic?.name ?? 'Topic');

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Short Notes • $resolvedTopicName',
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamilyPoppins,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.headlineDark,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (snapshot.connectionState == ConnectionState.waiting)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: AppColors.orange500,
                        ),
                      ),
                    )
                  else if (snapshot.hasError)
                    Text(
                      AppErrorState.friendlyMessage(
                        snapshot.error,
                        fallbackMessage:
                            'Unable to load related short notes. Please try again.',
                      ),
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 12.5,
                        color: AppColors.error,
                      ),
                    )
                  else if (notes.isEmpty) ...[
                    const Text(
                      'No directly linked short notes were returned for this topic.',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if ((subjectId != null && subjectId.isNotEmpty) ||
                        (subjectName != null && subjectName.isNotEmpty)) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: () {
                            Navigator.of(sheetCtx).pop();
                            context.push(
                              '${RouteNames.noteDetail}'
                              '?subject=${Uri.encodeComponent(subjectName ?? '')}'
                              '&subjectId=${Uri.encodeComponent(subjectId ?? '')}'
                              '&gradeLevel=${Uri.encodeComponent(gradeLevel != null ? 'Grade $gradeLevel' : '')}'
                              '&topicId=${Uri.encodeComponent(topicId)}'
                              '&topicName=${Uri.encodeComponent(resolvedTopicName)}',
                            );
                          },
                          child: const Text('Browse Subject Notes'),
                        ),
                      ),
                    ],
                  ] else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: notes.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, idx) {
                          final n = notes[idx];
                          return _RecommendedShortNoteTile(
                            note: n,
                            onTap: () {
                              Navigator.of(sheetCtx).pop();
                              openRecommendedShortNote(
                                context,
                                n,
                                fallbackSubjectId: subjectId,
                                fallbackSubjectName: subjectName,
                                fallbackGradeLabel: gradeLevel != null
                                    ? 'Grade $gradeLevel'
                                    : null,
                                fallbackTopicId: topicId,
                                fallbackTopicName: resolvedTopicName,
                              );
                            },
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}
