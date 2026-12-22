import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'core/constants/app_constants.dart';
import 'core/router/app_router.dart';
import 'core/router/route_names.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/app_snackbar.dart';
import 'features/authentication/bloc/auth_bloc.dart';
import 'features/profile/bloc/profile_bloc.dart';

/// Root application widget configuring theme, router, and global session-expiry handling.
class KutaApp extends StatelessWidget {
  const KutaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: AppConstants.appName,
      theme: AppTheme.lightTheme,
      routerConfig: AppRouter.router,
      debugShowCheckedModeBanner: false,
      builder: (context, child) {
        final content = child ?? const SizedBox.shrink();
        AuthBloc? authBloc;
        try {
          authBloc = context.read<AuthBloc>();
        } catch (_) {}

        if (authBloc == null) return content;

        return BlocListener<AuthBloc, AuthState>(
          listenWhen: (_, current) =>
              current is AuthUnauthenticated && current.sessionExpired,
          listener: (context, state) {
            try {
              context.read<ProfileBloc>().add(const ProfileResetRequested());
            } catch (_) {}
            AppRouter.router.go(RouteNames.login);
            final navContext =
                AppRouter.router.routerDelegate.navigatorKey.currentContext;
            if (navContext != null && navContext.mounted) {
              AppSnackBar.showError(
                navContext,
                'Your session expired. Please log in again.',
                title: 'Session Expired',
              );
            }
          },
          child: content,
        );
      },
    );
  }
}
