import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/clock_logo.dart';
import '../../home/presentation/home_screen.dart';
import 'auth_controller.dart';
import 'auth_screen.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  static const String routePath = '/splash';

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..forward();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final userFuture = ref.read(authControllerProvider.future);
      await Future<void>.delayed(const Duration(milliseconds: 1600)); // let the logo animation play
      final user = await userFuture;
      if (!mounted) return;
      context.go(user == null ? AuthScreen.routePath : HomeScreen.routePath);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppTheme.heroGradient),
        child: Center(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final fade = Curves.easeOut.transform((_controller.value * 1.6).clamp(0.0, 1.0));
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClockLogo(size: 112, progress: _controller.value, onDark: true),
                  const SizedBox(height: 26),
                  Opacity(
                    opacity: fade,
                    child: Column(
                      children: [
                        Text.rich(
                          const TextSpan(children: [
                            TextSpan(text: 'Clock'),
                            TextSpan(text: 'AI', style: TextStyle(color: Color(0xFF4FD1E5))),
                          ]),
                          style: theme.textTheme.displaySmall?.copyWith(color: Colors.white),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'AI-assisted Clock Drawing Test screening',
                          style: theme.textTheme.bodyLarge?.copyWith(color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
