import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_client.dart';
import '../../../core/widgets/common.dart';
import '../../home/presentation/home_screen.dart';
import '../../result/data/scan_models.dart';
import '../../result/data/scan_repository.dart';
import '../../result/presentation/result_screen.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  static const String routePath = '/history';

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  HistoryFilter _filter = HistoryFilter.all;

  Future<void> _refresh() async {
    ref.invalidate(historyProvider);
    await ref.read(historyProvider.future).catchError((_) => <ScanResult>[]);
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(historyProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Screening history')),
      body: Column(
        children: [
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final f in HistoryFilter.values) ...[
                  ChoiceChip(
                    label: Text(f.label),
                    selected: f == _filter,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _filter = f),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          Expanded(
            child: history.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => ErrorState(message: extractApiError(error), onRetry: _refresh),
              data: (all) {
                final items = all.where(_filter.matches).toList();
                if (items.isEmpty) {
                  return RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView(children: [
                      const SizedBox(height: 60),
                      EmptyState(
                        icon: Icons.inventory_2_outlined,
                        title: all.isEmpty ? 'No screenings yet' : 'Nothing here',
                        message: all.isEmpty
                            ? 'Your analysed drawings will appear here.'
                            : 'No screening matches “${_filter.label}”.',
                      ),
                    ]),
                  );
                }
                return RefreshIndicator(
                  onRefresh: _refresh,
                  child: ScanGroupedList(
                    scans: items,
                    onOpen: (scan) => context.push('${ResultScreen.scanRoutePath}/${scan.scanId}'),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Scans grouped under "Today / Yesterday / 12 Mar 2026" headers.
class ScanGroupedList extends StatelessWidget {
  const ScanGroupedList({super.key, required this.scans, required this.onOpen, this.subtitleFor});

  final List<ScanResult> scans;
  final void Function(ScanResult) onOpen;
  final String Function(ScanResult)? subtitleFor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = <Widget>[];
    String? lastHeader;
    for (final scan in scans) {
      final header = _dayHeader(scan.createdAt);
      if (header != lastHeader) {
        rows.add(Padding(
          padding: EdgeInsets.fromLTRB(4, rows.isEmpty ? 6 : 18, 4, 8),
          child: Text(header, style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ));
        lastHeader = header;
      }
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: ScanTile(
          scan: scan,
          subtitle: subtitleFor?.call(scan) ?? formatRelative(scan.createdAt),
          onTap: () => onOpen(scan),
        ),
      ));
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: rows,
    );
  }

  static String _dayHeader(DateTime date) {
    final local = date.toLocal();
    final now = DateTime.now();
    final day = DateTime(local.year, local.month, local.day);
    final today = DateTime(now.year, now.month, now.day);
    if (day == today) return 'Today';
    if (day == today.subtract(const Duration(days: 1))) return 'Yesterday';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${local.day} ${months[local.month - 1]} ${local.year}';
  }
}
