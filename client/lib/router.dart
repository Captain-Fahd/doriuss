import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'auth/auth_notifier.dart';
import 'auth/forgot_password_screen.dart';
import 'auth/login_screen.dart';
import 'auth/register_screen.dart';
import 'shell/app_shell.dart';

const _publicRoutes = {'/login', '/register', '/forgot-password'};

/// Pure redirect logic, separated so it can be unit-tested.
///
/// - Loading (startup check or a request in flight): stay put. This is what
///   prevents the login screen flashing before a stored token is checked.
/// - Signed out (or error): anything but the public routes goes to /login.
/// - Signed in: / and the public routes go to /home.
String? authRedirect(AuthState state, String location) {
  return switch (state) {
    AuthLoading() => null,
    Authenticated() => (_publicRoutes.contains(location) || location == '/') ? '/home' : null,
    Unauthenticated() || AuthError() => _publicRoutes.contains(location) ? null : '/login',
  };
}

/// Built once per container: rebuilding GoRouter would reset navigation.
final routerProvider = Provider<GoRouter>((ref) {
  // GoRouter re-runs redirect when this fires; bump it on every auth change.
  final authChanged = ValueNotifier(0);
  ref.listen(authProvider, (_, _) => authChanged.value++);

  // Switching servers/channels swaps the whole shell; skip the page animation.
  Page<void> shell(GoRouterState state, {String? serverId, String? channelId}) => NoTransitionPage(
        key: state.pageKey,
        child: AppShell(serverId: serverId, channelId: channelId),
      );

  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: authChanged,
    redirect: (context, state) => authRedirect(ref.read(authProvider), state.matchedLocation),
    routes: [
      GoRoute(path: '/', builder: (context, state) => const SplashScreen()),
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(path: '/register', builder: (context, state) => const RegisterScreen()),
      GoRoute(path: '/forgot-password', builder: (context, state) => const ForgotPasswordScreen()),
      GoRoute(path: '/home', pageBuilder: (context, state) => shell(state)),
      GoRoute(
        path: '/servers/:serverId',
        pageBuilder: (context, state) => shell(state, serverId: state.pathParameters['serverId']),
        routes: [
          GoRoute(
            path: 'channels/:channelId',
            pageBuilder: (context, state) => shell(state,
                serverId: state.pathParameters['serverId'], channelId: state.pathParameters['channelId']),
          ),
        ],
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    authChanged.dispose();
  });
  return router;
});

/// Shown while checkStoredAuth() runs.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}
