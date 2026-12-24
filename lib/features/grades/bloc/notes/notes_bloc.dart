import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/cache/cache_manager.dart';
import '../../../../core/cache/cache_response.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/storage/storage_keys.dart';
import '../../models/content_access.dart';
import '../../models/curriculum_topic.dart';
import '../../models/note_models.dart';
import '../../services/notes_service.dart';

part 'notes_event.dart';
part 'notes_state.dart';

/// Manages Short Notes, Chapters, Lessons, and PDF interactions.
/// Backed exclusively by [CacheManager] with persistent multi-tier caching (L1 memory + L2 disk),
/// Stale-While-Revalidate (SWR) streaming, and grade-isolated storage keys.
class NotesBloc extends Bloc<NotesEvent, NotesState> {
  final NotesService _notesService;
  final CacheManager _cacheManager;

  int? _cachedExpandedSubjectIndex = 0;
  Map<int, String> _cachedSelectedGrades = {0: 'Grade 12'};
  String? _cachedCurriculumType;
  int? _cachedStudentGrade;
  final Set<String> _inProgressDownloads = {};
  final Set<String> _inProgressProgressUpdates = {};
  int _subjectDetailRequestId = 0;
  int _chapterLessonRequestId = 0;

  NotesBloc(this._notesService, {CacheManager? cacheManager})
    : _cacheManager = cacheManager ?? CacheManager.instance,
      super(const NotesInitial()) {
    on<LoadNotesSubjects>(_onLoadNotesSubjects);
    on<ToggleSubjectExpand>(_onToggleSubjectExpand);
    on<SelectGradeLevel>(_onSelectGradeLevel);
    on<LoadSubjectNotesDetail>(_onLoadSubjectNotesDetail);
    on<LoadChapterLessonDetail>(_onLoadChapterLessonDetail);
    on<UpdateChapterProgressEvent>(_onUpdateChapterProgress);
    on<DownloadChapterPdfEvent>(_onDownloadChapterPdf);
  }

  NotesService get notesService => _notesService;
  CacheManager get cacheManager => _cacheManager;

  String _cleanError(Object error) =>
      error.toString().replaceFirst('Exception: ', '').trim();

  NotesState _errorStateFor(
    Object error, {
    String? chapterId,
    String? subjectId,
  }) {
    if (error is ShortNotesLockedException) {
      return NotesLocked(
        error.message,
        chapterId: chapterId,
        subjectId: subjectId,
        title: error.chapterTitle,
        access: error.access,
      );
    }
    return NotesError(_cleanError(error));
  }

  List<NoteSubjectItem>? get cachedSubjects {
    if (state is NotesSubjectsLoaded) {
      return (state as NotesSubjectsLoaded).subjects;
    }
    final grade = _cachedStudentGrade ?? 12;
    return _cacheManager.getMemoryCached<List<NoteSubjectItem>>(
      '${StorageKeys.notesSubjectsCache}_grade_$grade',
    );
  }

  int? get cachedExpandedSubjectIndex => _cachedExpandedSubjectIndex;
  Map<int, String> get cachedSelectedGrades => _cachedSelectedGrades;
  String? get cachedCurriculumType => _cachedCurriculumType;
  int? get cachedStudentGrade => _cachedStudentGrade;

  String _detailCacheKey(
    String id, {
    int? gradeLevel,
    String? topicId,
    int? year,
  }) {
    final gradeSuffix = gradeLevel != null ? '_grade_$gradeLevel' : '';
    final topicSuffix = (topicId != null && topicId.isNotEmpty)
        ? '_topic_$topicId'
        : '';
    final yearSuffix = year != null ? '_year_$year' : '';
    return '${StorageKeys.notesSubjectDetailCache(id)}$gradeSuffix$topicSuffix$yearSuffix';
  }

  /// Retrieves cached SubjectNotesDetail directly from [CacheManager]'s L1 memory.
  SubjectNotesDetail? getCachedDetail(
    String id, {
    int? gradeLevel,
    String? topicId,
    int? year,
  }) {
    return _cacheManager.getMemoryCached<SubjectNotesDetail>(
      _detailCacheKey(id, gradeLevel: gradeLevel, topicId: topicId, year: year),
    );
  }

  /// Retrieves cached LessonDetail directly from [CacheManager]'s L1 memory.
  LessonDetail? getCachedLesson(String id) => _cacheManager
      .getMemoryCached<LessonDetail>(StorageKeys.notesChapterLessonCache(id));

  Future<void> _onLoadNotesSubjects(
    LoadNotesSubjects event,
    Emitter<NotesState> emit,
  ) async {
    if (event.studentGrade != null) {
      _cachedStudentGrade = event.studentGrade;
    }
    final grade = _cachedStudentGrade ?? 12;
    final key = '${StorageKeys.notesSubjectsCache}_grade_$grade';

    final memorySubjects = _cacheManager.getMemoryCached<List<NoteSubjectItem>>(
      key,
    );
    final hasUsableMemory = memorySubjects != null && memorySubjects.isNotEmpty;
    if (!hasUsableMemory || event.forceRefresh || state is NotesError) {
      emit(const NotesLoading());
    }

    try {
      await emit.forEach<CacheResponse<List<NoteSubjectItem>>>(
        _cacheManager.watch<List<NoteSubjectItem>>(
          key: key,
          ttl: const Duration(minutes: 5),
          networkFetch: () {
            final service = _notesService;
            if (service is GradeAwareNotesService) {
              return (service as GradeAwareNotesService)
                  .getShortNotesSubjectsForGrade(
                    gradeLevel: _cachedStudentGrade,
                  );
            }
            return service.getShortNotesSubjects();
          },
          fromJson: NoteSubjectItem.listFromJsonString,
          toJson: NoteSubjectItem.listToJsonString,
          guard: (subjects) {
            // Do not treat a cached empty result as authoritative. It would
            // hide subjects inserted on the backend until the cache expires.
            if (subjects.isEmpty) return false;
            if (_cachedStudentGrade == null) return true;
            final firstGrade = subjects.firstOrNull?.studentGrade;
            return firstGrade == null || firstGrade == _cachedStudentGrade;
          },
          forceRefresh: event.forceRefresh,
        ),
        onData: (response) {
          final subjects = response.data;
          _cachedCurriculumType = subjects.firstOrNull?.curriculumType;
          _cachedStudentGrade =
              subjects.firstOrNull?.studentGrade ?? _cachedStudentGrade;
          if (event.forceRefresh) {
            _cachedExpandedSubjectIndex = 0;
            _cachedSelectedGrades = {};
          }
          return NotesSubjectsLoaded(
            subjects: subjects,
            expandedSubjectIndex: _cachedExpandedSubjectIndex,
            selectedGrades: _cachedSelectedGrades,
            curriculumType: _cachedCurriculumType,
            studentGrade: _cachedStudentGrade,
          );
        },
        onError: (e, _) => _errorStateFor(e),
      );
    } catch (e) {
      emit(_errorStateFor(e));
    }
  }

  void _onToggleSubjectExpand(
    ToggleSubjectExpand event,
    Emitter<NotesState> emit,
  ) {
    _cachedExpandedSubjectIndex = _cachedExpandedSubjectIndex == event.index
        ? null
        : event.index;

    if (state is NotesSubjectsLoaded) {
      final current = state as NotesSubjectsLoaded;
      emit(
        _cachedExpandedSubjectIndex == null
            ? current.copyWith(clearExpandedSubject: true)
            : current.copyWith(
                expandedSubjectIndex: _cachedExpandedSubjectIndex,
              ),
      );
    }
  }

  void _onSelectGradeLevel(SelectGradeLevel event, Emitter<NotesState> emit) {
    final newMap = Map<int, String>.from(_cachedSelectedGrades);
    newMap[event.subjectIndex] = event.gradeName;
    _cachedSelectedGrades = newMap;

    if (state is NotesSubjectsLoaded) {
      final current = state as NotesSubjectsLoaded;
      emit(current.copyWith(selectedGrades: _cachedSelectedGrades));
    }
  }

  Future<SubjectNotesDetail> _fetchSubjectDetailForEvent(
    LoadSubjectNotesDetail event,
  ) async {
    if (event.year == null) {
      return _notesService.getSubjectNotesDetails(
        event.subjectId,
        gradeLevel: event.gradeLevel,
        topicId: event.topicId,
      );
    }

    final filteredService = _notesService as Object;
    if (filteredService is! FilteredNotesService) {
      throw Exception('Year filtering is not supported by this notes service.');
    }
    final chapters = await filteredService.getFilteredShortNotes(
      subjectId: event.subjectId,
      topicId: event.topicId,
      gradeLevel: event.gradeLevel,
      year: event.year,
    );
    var baseDetail = getCachedDetail(
      event.subjectId,
      gradeLevel: event.gradeLevel,
    );
    if (baseDetail == null) {
      try {
        baseDetail = await _notesService.getSubjectNotesDetails(
          event.subjectId,
          gradeLevel: event.gradeLevel,
          topicId: event.topicId,
        );
      } catch (_) {
        baseDetail = null;
      }
    }
    final mergedTopics = <CurriculumTopic>[
      ...?baseDetail?.availableTopics,
      for (final chapter in chapters) ...chapter.topics,
    ];
    final seenTopics = <String>{};
    final uniqueTopics = <CurriculumTopic>[];
    for (final t in mergedTopics) {
      final key = t.id.isNotEmpty ? t.id : t.name.toLowerCase();
      if (key.isNotEmpty && seenTopics.add(key)) {
        uniqueTopics.add(t);
      }
    }

    return SubjectNotesDetail(
      subjectId: baseDetail?.subjectId ?? event.subjectId,
      subjectTitle:
          baseDetail?.subjectTitle ??
          chapters.firstOrNull?.subjectName ??
          'Subject Notes',
      gradeLevel: event.gradeLevel != null
          ? 'Grade ${event.gradeLevel}'
          : (baseDetail?.gradeLevel ?? 'Grade 12'),
      totalChapters: chapters.length,
      totalFileSize: baseDetail?.totalFileSize ?? '',
      downloadAllUrl: baseDetail?.downloadAllUrl ?? '',
      chapters: chapters,
      requiresGradeSelection: baseDetail?.requiresGradeSelection ?? true,
      studentGrade: baseDetail?.studentGrade,
      selectedGrade: event.gradeLevel ?? baseDetail?.selectedGrade,
      availableGrades: baseDetail?.availableGrades ?? const [],
      availableTopics: uniqueTopics,
      curriculumType: baseDetail?.curriculumType,
      access: baseDetail?.access ?? const ContentAccess.free(),
    );
  }

  Future<void> _onLoadSubjectNotesDetail(
    LoadSubjectNotesDetail event,
    Emitter<NotesState> emit,
  ) async {
    final requestId = ++_subjectDetailRequestId;
    final key = _detailCacheKey(
      event.subjectId,
      gradeLevel: event.gradeLevel,
      topicId: event.topicId,
      year: event.year,
    );

    // Immediately emit loading state to clear previous grade/subject/topic data
    emit(const NotesLoading());

    try {
      await emit.forEach<CacheResponse<SubjectNotesDetail>>(
        _cacheManager.watch<SubjectNotesDetail>(
          key: key,
          ttl: const Duration(minutes: 5),
          forceRefresh: event.forceRefresh,
          guard: (detail) {
            // Empty detail responses are valid network results, but should
            // not block newly uploaded chapters from being fetched later.
            if (detail.chapters.isEmpty) return false;
            if (event.gradeLevel != null) {
              final g =
                  detail.selectedGrade ??
                  RegExp(r'\d+').firstMatch(detail.gradeLevel)?.group(0);
              if (g != null && int.tryParse(g.toString()) != event.gradeLevel) {
                return false;
              }
            }
            return true;
          },
          networkFetch: () => _fetchSubjectDetailForEvent(event),
          fromJson: SubjectNotesDetail.fromJsonString,
          toJson: (d) => d.toJsonString(),
        ),
        onData: (response) {
          if (requestId != _subjectDetailRequestId) return const NotesLoading();
          return SubjectNotesDetailLoaded(
            detail: response.data,
            subjectId: event.subjectId,
            gradeLevel: event.gradeLevel,
            topicId: event.topicId,
            year: event.year,
          );
        },
        onError: (e, _) => requestId != _subjectDetailRequestId
            ? const NotesLoading()
            : _errorStateFor(e, subjectId: event.subjectId),
      );
    } catch (e) {
      if (requestId == _subjectDetailRequestId) {
        emit(_errorStateFor(e, subjectId: event.subjectId));
      }
    }
  }

  Future<void> _onLoadChapterLessonDetail(
    LoadChapterLessonDetail event,
    Emitter<NotesState> emit,
  ) async {
    final requestId = ++_chapterLessonRequestId;
    final key = StorageKeys.notesChapterLessonCache(event.chapterId);

    // Immediately emit loading state to clear previous lesson data
    emit(const NotesLoading());

    try {
      await emit.forEach<CacheResponse<LessonDetail>>(
        _cacheManager.watch<LessonDetail>(
          key: key,
          ttl: const Duration(minutes: 5),
          forceRefresh: event.forceRefresh,
          guard: (lesson) {
            if (lesson.access.requiresPurchase || lesson.access.isPreview) {
              return false;
            }
            if (lesson.chapterId.isNotEmpty &&
                lesson.chapterId != event.chapterId) {
              return false;
            }
            return true;
          },
          networkFetch: () =>
              _notesService.getChapterNoteDetail(event.chapterId),
          fromJson: LessonDetail.fromJsonString,
          toJson: (l) => l.toJsonString(),
        ),
        onData: (response) {
          if (requestId != _chapterLessonRequestId) return const NotesLoading();
          return LessonDetailLoaded(
            lesson: response.data,
            chapterId: event.chapterId,
          );
        },
        onError: (e, _) => requestId != _chapterLessonRequestId
            ? const NotesLoading()
            : _errorStateFor(e, chapterId: event.chapterId),
      );
    } catch (e) {
      if (requestId == _chapterLessonRequestId) {
        emit(_errorStateFor(e, chapterId: event.chapterId));
      }
    }
  }

  Future<void> _onUpdateChapterProgress(
    UpdateChapterProgressEvent event,
    Emitter<NotesState> emit,
  ) async {
    if (event.chapterId.trim().isEmpty) return;
    if (_inProgressProgressUpdates.contains(event.chapterId)) return;

    final initialState = state;
    if (initialState is LessonDetailLoaded) {
      if (initialState.chapterId != event.chapterId) return;
      if (event.isRead && initialState.lesson.progressPercent >= 1.0) {
        return;
      }
      _inProgressProgressUpdates.add(event.chapterId);
      emit(
        initialState.copyWith(isProgressSaving: true, clearProgressError: true),
      );
    } else {
      _inProgressProgressUpdates.add(event.chapterId);
    }

    try {
      final service = _notesService as Object;
      dynamic serverProgress;
      if (service is NotesProgressService) {
        serverProgress = await service.updateChapterReadingProgress(
          event.chapterId,
          isRead: event.isRead,
        );
      }
      final fallbackProgress = event.isRead ? 1.0 : 0.0;
      final rawProgress = serverProgress is num
          ? serverProgress.toDouble()
          : fallbackProgress;
      final resolvedProgress = rawProgress.clamp(0.0, 1.0).toDouble();

      final current = state;
      if (current is LessonDetailLoaded &&
          current.chapterId == event.chapterId) {
        final updatedLesson = current.lesson.copyWith(
          progressPercent: resolvedProgress,
        );
        emit(
          current.copyWith(
            lesson: updatedLesson,
            isProgressSaving: false,
            clearProgressError: true,
          ),
        );
      }
    } catch (e) {
      final current = state;
      if (current is LessonDetailLoaded &&
          current.chapterId == event.chapterId) {
        emit(
          current.copyWith(
            isProgressSaving: false,
            progressError: _cleanError(e),
          ),
        );
      }
    } finally {
      _inProgressProgressUpdates.remove(event.chapterId);
    }
  }

  Future<void> _onDownloadChapterPdf(
    DownloadChapterPdfEvent event,
    Emitter<NotesState> emit,
  ) async {
    if (_inProgressDownloads.contains(event.chapterId)) return;
    _inProgressDownloads.add(event.chapterId);

    try {
      String url = '';
      if (event.pdfUrl != null && event.pdfUrl!.trim().isNotEmpty) {
        url = event.pdfUrl!.trim();
        if (!url.startsWith('http://') && !url.startsWith('https://')) {
          final base = ApiEndpoints.baseUrl.trimRight().replaceAll(
            RegExp(r'/api$'),
            '',
          );
          final path = url.startsWith('/') ? url : '/$url';
          url = '$base$path';
        }
      } else {
        url = await _notesService.downloadChapterPdf(event.chapterId);
      }

      if (url.isEmpty) {
        throw Exception('PDF download URL not available');
      }

      final uri = Uri.tryParse(url);
      final launched = uri != null && uri.isAbsolute
          ? await launchUrl(uri, mode: LaunchMode.externalApplication)
          : false;
      if (!launched) {
        throw Exception('Could not open PDF. Please try again.');
      }

      final current = state;
      if (current is SubjectNotesDetailLoaded) {
        emit(
          current.copyWith(activeDownloadMessage: 'Opened PDF in your device.'),
        );
      } else if (current is LessonDetailLoaded &&
          current.chapterId == event.chapterId) {
        emit(
          current.copyWith(
            actionMessage: 'Opened PDF in your device.',
            clearActionError: true,
          ),
        );
      }
    } catch (e) {
      final message = _cleanError(e);
      final current = state;
      if (current is LessonDetailLoaded &&
          current.chapterId == event.chapterId) {
        emit(current.copyWith(actionError: message, clearActionMessage: true));
      } else if (current is SubjectNotesDetailLoaded) {
        emit(
          current.copyWith(activeDownloadMessage: 'Download failed: $message'),
        );
      }
    } finally {
      _inProgressDownloads.remove(event.chapterId);
    }
  }
}
