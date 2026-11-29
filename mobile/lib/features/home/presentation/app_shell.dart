import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../auth/presentation/auth_controller.dart';

/// Bottom navigation: Home · History · Team (team database for doctors/admins only).
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(authControllerProvider).valueOrNull?.role ?? 'regular';
    final showTeam = role == 'doctor' || role == 'admin';

    final destinations = <(int, NavigationDestination)>[
      (0, const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Home')),
      (1, const NavigationDestination(icon: Icon(Icons.history_rounded), selectedIcon: Icon(Icons.history_rounded), label: 'History')),
      if (showTeam)
        (2, const NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups_rounded), label: 'Team')),
    ];
    final selected = destinations.indexWhere((d) => d.$1 == shell.currentIndex).clamp(0, destinations.length - 1);

    return Scaffold(
      body: shell,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
        ),
        child: NavigationBar(
          selectedIndex: selected,
          destinations: [for (final d in destinations) d.$2],
          onDestinationSelected: (i) {
            final branch = destinations[i].$1;
            shell.goBranch(branch, initialLocation: branch == shell.currentIndex);
          },
        ),
      ),
    );
  }
}
