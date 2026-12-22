import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/cache/cache_manager.dart';
import '../../../core/constants/academic_stream.dart';
import '../../../core/constants/grade_level.dart';
import '../models/register_request.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';

part 'auth_event.dart';
part 'auth_state.dart';

/// Manages the full authentication lifecycle:
/// session restoration on startup, registration, login, and logout.
///
/// Inject via [BlocProvider] at or above any route that needs auth context.
class AuthBloc extends Bloc<AuthEvent, AuthState> {
  final AuthService _authService;

  AuthBloc(this._authService) : super(const AuthInitial()) {
    on<AuthCheckRequested>(_onAuthCheckRequested);
    on<RegisterRequested>(_onRegisterRequested);
    on<AcademicProfileUpdated>(_onAcademicProfileUpdated);
    on<LoginRequested>(_onLoginRequested);
    on<GoogleSignInRequested>(_onGoogleSignInRequested);
    on<LogoutRequested>(_onLogoutRequested);
    on<SessionExpired>(_onSessionExpired);
  }

  /// Exposes the underlying [AuthService] so child widgets/blocs can share
  /// the same singleton instance without creating a duplicate.
  AuthService get authService => _authService;

  // ── Session Check ──────────────────────────────────────────────────────
  Future<void> _onAuthCheckRequested(
    AuthCheckRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(const AuthLoading());
    try {
      final user = await _authService.getCurrentUser();
      if (user != null) {
        emit(AuthAuthenticated(user));
      } else {
        emit(const AuthUnauthenticated());
      }
    } catch (_) {
      emit(const AuthUnauthenticated());
    }
  }

  // ── Register ───────────────────────────────────────────────────────────
  Future<void> _onRegisterRequested(
    RegisterRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(const AuthLoading());
    try {
      final request = RegisterRequest(
        name: event.name,
        email: event.email,
        password: event.password,
        gradeLevel: event.gradeLevel,
      );
      final user = await _authService.register(request);
      emit(AuthRegisterSuccess(user.name, email: user.email));
    } on AuthException catch (e) {
      emit(AuthFailure(e.message));
    } catch (_) {
      emit(const AuthFailure('Something went wrong. Please try again.'));
    }
  }

  // ── Update Academic Profile ───────────────────────────────────────────
  Future<void> _onAcademicProfileUpdated(
    AcademicProfileUpdated event,
    Emitter<AuthState> emit,
  ) async {
    try {
      final updated =
          event.user ??
          await _authService.updateAcademicProfile(
            gradeLevel: event.gradeLevel,
            stream: event.stream,
          );
      emit(AuthAuthenticated(updated));
    } on AuthException catch (e) {
      emit(AuthFailure(e.message));
    } catch (_) {
      emit(const AuthFailure('Failed to update your academic profile.'));
    }
  }

  // ── Login ──────────────────────────────────────────────────────────────
  Future<void> _onLoginRequested(
    LoginRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(const AuthLoading());
    try {
      final user = await _authService.login(
        email: event.email,
        password: event.password,
      );
      emit(AuthAuthenticated(user));
    } on AuthException catch (e) {
      emit(AuthFailure(e.message));
    } catch (_) {
      emit(const AuthFailure('Something went wrong. Please try again.'));
    }
  }

  // ── Google Sign-In ─────────────────────────────────────────────────────
  Future<void> _onGoogleSignInRequested(
    GoogleSignInRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(const AuthLoading());
    try {
      final user = await _authService.signInWithGoogle();
      emit(AuthAuthenticated(user));
    } on AuthException catch (e) {
      emit(AuthFailure(e.message));
    } catch (_) {
      emit(const AuthFailure('Something went wrong. Please try again.'));
    }
  }

  // ── Logout ─────────────────────────────────────────────────────────────
  Future<void> _onLogoutRequested(
    LogoutRequested event,
    Emitter<AuthState> emit,
  ) async {
    await _authService.logout();
    await CacheManager.instance.clearAll();
    emit(const AuthUnauthenticated());
  }

  // ── Session Expired ────────────────────────────────────────────────────
  Future<void> _onSessionExpired(
    SessionExpired event,
    Emitter<AuthState> emit,
  ) async {
    await _authService.logout();
    await CacheManager.instance.clearAll();
    emit(const AuthUnauthenticated(sessionExpired: true));
  }
}
