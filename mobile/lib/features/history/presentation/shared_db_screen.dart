import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common.dart';
import '../../home/presentation/home_screen.dart';
import '../../result/data/scan_models.dart';
import '../../result/data/scan_repository.dart';
import '../../result/presentation/result_screen.dart';
import 'history_screen.dart';

/// Doctors' shared team database.
class SharedDbScreen extends ConsumerWidget {
  const SharedDbScreen({super.key});

  static const String routePath = '/team';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shared = ref.watch(sharedScansProvider);
    final theme = Theme.of(context);

    Future<void> refresh() async {
      ref.invalidate(sharedScansProvider);
      await ref.read(sharedScansProvider.future).catchError((_) => <ScanResult>[]);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Team database')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.cyan.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  const Icon(Icons.lock_outline_rounded, color: AppColors.cyan, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Screenings shared by your team. Visible to doctors and administrators only.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: shared.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => ErrorState(message: extractApiError(error), onRetry: refresh),
              data: (items) => items.isEmpty
                  ? RefreshIndicator(
                      onRefresh: refresh,
                      child: ListView(children: const [
                        SizedBox(height: 60),
                        EmptyState(
                          icon: Icons.groups_outlined,
                          title: 'No shared screenings',
                          message: 'Open a result and tap the share icon to add it here.',
                        ),
                      ]),
                    )
                  : RefreshIndicator(
                      onRefresh: refresh,
                      child: ScanGroupedList(
                        scans: items,
                        subtitleFor: (scan) => 'Shared · ${formatRelative(scan.createdAt)}',
                        onOpen: (scan) => context.push('${ResultScreen.scanRoutePath}/${scan.scanId}'),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
