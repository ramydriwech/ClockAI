import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/widgets/common.dart';
import '../features/auth/presentation/auth_screen.dart';
import '../features/auth/presentation/splash_screen.dart';
import '../features/camera/presentation/capture_screen.dart';
import '../features/history/presentation/history_screen.dart';
import '../features/history/presentation/shared_db_screen.dart';
import '../features/home/presentation/app_shell.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/result/presentation/result_screen.dart';

/// Image picked or captured by the user, handed to the analysis screen.
class UploadPayload {
  const UploadPayload({required this.bytes, required this.fileName});

  final Uint8List bytes;
  final String fileName;
}

final _rootKey = GlobalKey<NavigatorState>();

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: _rootKey,
    initialLocation: SplashScreen.routePath,
    routes: [
      GoRoute(path: SplashScreen.routePath, builder: (_, _) => const SplashScreen()),
      GoRoute(path: AuthScreen.routePath, builder: (_, _) => const AuthScreen()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(path: HomeScreen.routePath, builder: (_, _) => const HomeScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: HistoryScreen.routePath, builder: (_, _) => const HistoryScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: SharedDbScreen.routePath, builder: (_, _) => const SharedDbScreen()),
          ]),
        ],
      ),
      GoRoute(
        path: CaptureScreen.routePath,
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const CaptureScreen(),
      ),
      GoRoute(
        path: ResultScreen.analysisRoutePath,
        parentNavigatorKey: _rootKey,
        builder: (context, state) {
          final payload = state.extra;
          if (payload is! UploadPayload) {
            return const _RouteError(message: 'No image to analyse.');
          }
          return ResultScreen.upload(payload: payload);
        },
      ),
      GoRoute(
        path: '${ResultScreen.scanRoutePath}/:scanId',
        parentNavigatorKey: _rootKey,
        builder: (context, state) => ResultScreen.saved(scanId: state.pathParameters['scanId']!),
      ),
    ],
    errorBuilder: (context, state) => _RouteError(message: state.error.toString()),
  );
});

class _RouteError extends StatelessWidget {
  const _RouteError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: EmptyState(icon: Icons.explore_off_rounded, title: 'Page not found', message: message),
    );
  }
}
