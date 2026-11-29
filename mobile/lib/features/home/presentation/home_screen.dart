import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/app_router.dart';
import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/clock_logo.dart';
import '../../../core/widgets/common.dart';
import '../../auth/data/auth_models.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../auth/presentation/auth_screen.dart';
import '../../camera/presentation/capture_screen.dart';
import '../../history/presentation/history_screen.dart';
import '../../notifications/data/model_update_models.dart';
import '../../notifications/data/model_update_repository.dart';
import '../../result/data/scan_models.dart';
import '../../result/data/scan_repository.dart';
import '../../result/presentation/result_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  static const String routePath = '/home';

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _picker = ImagePicker();
  bool _updatingModel = false;

  Future<void> _takePhoto() async {
    if (kIsWeb) {
      await _pick(ImageSource.camera);
    } else {
      await context.push(CaptureScreen.routePath);
    }
    ref.invalidate(historyProvider);
  }

  Future<void> _pick(ImageSource source) async {
    try {
      final file = await _picker.pickImage(source: source, imageQuality: 95);
      if (file == null || !mounted) return;
      final payload = UploadPayload(bytes: await file.readAsBytes(), fileName: file.name);
      if (!mounted) return;
      await context.push(ResultScreen.analysisRoutePath, extra: payload);
      ref.invalidate(historyProvider);
    } catch (error) {
      _snack('Could not open the image: $error');
    }
  }

  Future<void> _handleModelUpdate(String requestId, bool approve) async {
    setState(() => _updatingModel = true);
    try {
      final repo = ref.read(modelUpdateRepositoryProvider);
      approve ? await repo.approve(requestId) : await repo.reject(requestId);
      ref.invalidate(modelUpdateStatusProvider);
      _snack(approve ? 'Model update approved — fine-tuning started.' : 'Model update rejected.');
    } catch (error) {
      _snack(extractApiError(error));
    }
    if (mounted) setState(() => _updatingModel = false);
  }

  void _snack(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _refresh() async {
    ref.invalidate(historyProvider);
    ref.invalidate(modelUpdateStatusProvider);
    await ref.read(historyProvider.future).catchError((_) => <ScanResult>[]);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider).valueOrNull;
    final history = ref.watch(historyProvider);
    final modelStatus = ref.watch(modelUpdateStatusProvider).valueOrNull;
    final theme = Theme.of(context);

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Header and the overlapping "New screening" card live in one Stack so the card paints on top.
            SliverToBoxAdapter(
              child: Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 150),
                    child: _Header(user: user, onProfile: () => _showProfile(user)),
                  ),
                  Positioned(
                    left: 18,
                    right: 18,
                    bottom: 0,
                    child: _NewScreeningCard(
                      onCamera: _takePhoto,
                      onGallery: () => _pick(ImageSource.gallery),
                    ),
                  ),
                ],
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 24),
              sliver: SliverList.list(
                children: [
                  if (modelStatus != null && !modelStatus.isNone) ...[
                    _ModelUpdateCard(
                      status: modelStatus,
                      isAdmin: user?.role == 'admin',
                      busy: _updatingModel,
                      onDecision: _handleModelUpdate,
                    ),
                    const SizedBox(height: 16),
                  ],
                  _Stats(history: history.valueOrNull ?? const []),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(child: Text('Recent screenings', style: theme.textTheme.titleMedium)),
                      TextButton(
                        onPressed: () => context.go(HistoryScreen.routePath),
                        child: const Text('See all'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ...history.when(
                    data: (items) => items.isEmpty
                        ? [
                            const Card(
                              child: Padding(
                                padding: EdgeInsets.symmetric(vertical: 8),
                                child: EmptyState(
                                  icon: Icons.draw_outlined,
                                  title: 'No screenings yet',
                                  message: 'Photograph or upload a clock drawing to get the first score.',
                                ),
                              ),
                            ),
                          ]
                        : [
                            for (final scan in items.take(3)) ...[
                              ScanTile(
                                scan: scan,
                                subtitle: formatRelative(scan.createdAt),
                                onTap: () => context.push('${ResultScreen.scanRoutePath}/${scan.scanId}'),
                              ),
                              const SizedBox(height: 10),
                            ],
                          ],
                    loading: () => [const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))],
                    error: (error, _) => [ErrorState(message: extractApiError(error), onRetry: _refresh)],
                  ),
                  const SizedBox(height: 14),
                  const _HowItWorks(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showProfile(AuthUser? user) {
    if (user == null) return;
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: _Avatar(name: user.fullName, size: 64)),
                const SizedBox(height: 12),
                Text(user.fullName, textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
                Text(
                  user.email,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 10),
                Center(child: Pill(label: roleLabel(user.role), color: AppColors.cyan, icon: roleIcon(user.role))),
                const SizedBox(height: 18),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.dns_outlined),
                  title: const Text('Server'),
                  subtitle: Text(AppConfig.apiBaseUrl),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                  onPressed: () async {
                    Navigator.of(sheetContext).pop();
                    await ref.read(authControllerProvider.notifier).logout();
                    if (mounted) context.go(AuthScreen.routePath);
                  },
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Sign out'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

String roleLabel(String role) => switch (role) {
  'doctor' => 'Doctor',
  'admin' => 'Administrator',
  _ => 'Patient',
};

IconData roleIcon(String role) => switch (role) {
  'doctor' => Icons.medical_services_rounded,
  'admin' => Icons.admin_panel_settings_rounded,
  _ => Icons.person_rounded,
};

class _Header extends StatelessWidget {
  const _Header({required this.user, required this.onProfile});

  final AuthUser? user;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = user?.fullName.split(' ').first ?? '';
    final greeting = switch (DateTime.now().hour) {
      < 12 => 'Good morning',
      < 18 => 'Good afternoon',
      _ => 'Good evening',
    };
    return Container(
      decoration: const BoxDecoration(
        gradient: AppTheme.heroGradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 16, 58),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const ClockAiWordmark(onDark: true, size: 30),
                  const Spacer(),
                  InkWell(
                    customBorder: const CircleBorder(),
                    onTap: onProfile,
                    child: _Avatar(name: user?.fullName ?? '?', size: 40, onDark: true),
                  ),
                ],
              ),
              const SizedBox(height: 26),
              Text('$greeting,', style: theme.textTheme.bodyLarge?.copyWith(color: Colors.white70)),
              const SizedBox(height: 2),
              Text(name.isEmpty ? 'Welcome' : name, style: theme.textTheme.headlineMedium?.copyWith(color: Colors.white)),
              const SizedBox(height: 10),
              if (user != null)
                Pill(label: roleLabel(user!.role), color: Colors.white, icon: roleIcon(user!.role)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, required this.size, this.onDark = false});

  final String name;
  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final initials = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2).map((p) => p[0].toUpperCase()).join();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: onDark ? Colors.white.withValues(alpha: 0.14) : AppColors.cyan.withValues(alpha: 0.15),
        border: Border.all(color: onDark ? Colors.white24 : AppColors.cyan.withValues(alpha: 0.4)),
      ),
      child: Text(
        initials.isEmpty ? '?' : initials,
        style: TextStyle(
          color: onDark ? Colors.white : AppColors.cyan,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.36,
        ),
      ),
    );
  }
}

class _NewScreeningCard extends StatelessWidget {
  const _NewScreeningCard({required this.onCamera, required this.onGallery});

  final VoidCallback onCamera;
  final VoidCallback onGallery;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      elevation: 8,
      shadowColor: AppColors.navy.withValues(alpha: 0.16),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.cyan.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.draw_rounded, color: AppColors.cyan),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('New screening', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        'Ask the patient to draw a clock showing 11:10, then capture it.',
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onCamera,
                    icon: const Icon(Icons.photo_camera_rounded),
                    label: const Text('Take photo'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onGallery,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Upload'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({required this.history});

  final List<ScanResult> history;

  @override
  Widget build(BuildContext context) {
    final awaiting = history.where((s) => s.reviewState == ReviewState.awaiting).length;
    final corrected = history.where((s) => s.reviewState == ReviewState.corrected).length;
    return Row(
      children: [
        _StatTile(value: '${history.length}', label: 'Screenings', icon: Icons.folder_copy_outlined, color: AppColors.navy),
        const SizedBox(width: 10),
        _StatTile(value: '$awaiting', label: 'To review', icon: Icons.schedule_rounded, color: AppColors.warning),
        const SizedBox(width: 10),
        _StatTile(value: '$corrected', label: 'Corrected', icon: Icons.edit_rounded, color: AppColors.danger),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.value, required this.label, required this.icon, required this.color});

  final String value;
  final String label;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tint = theme.brightness == Brightness.dark && color == AppColors.navy ? AppColors.cyan : color;
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: tint),
              const SizedBox(height: 10),
              Text(value, style: theme.textTheme.headlineSmall),
              Text(label, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModelUpdateCard extends StatelessWidget {
  const _ModelUpdateCard({required this.status, required this.isAdmin, required this.busy, required this.onDecision});

  final ModelUpdateStatus status;
  final bool isAdmin;
  final bool busy;
  final void Function(String requestId, bool approve) onDecision;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (title, subtitle, color, icon) = switch (status.status) {
      'pending' => ('Model update awaiting approval', 'Enough clinician corrections were collected to fine-tune the model.', AppColors.warning, Icons.pending_actions_rounded),
      'approved' || 'running' => ('Model fine-tuning in progress', 'The current model keeps serving predictions meanwhile.', AppColors.info, Icons.model_training_rounded),
      'completed' => ('New model version deployed', 'Predictions now use the fine-tuned model.', AppColors.success, Icons.rocket_launch_rounded),
      'rejected' => ('Model update rejected', 'The administrator declined the last update request.', AppColors.danger, Icons.block_rounded),
      _ => ('Model update: ${status.status}', '', AppColors.info, Icons.info_outline_rounded),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleSmall),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(subtitle, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                      ],
                      if (status.pendingCount != null) ...[
                        const SizedBox(height: 6),
                        Pill(label: '${status.pendingCount} corrections collected', color: color),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (isAdmin && status.isPending && status.requestId != null) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: busy ? null : () => onDecision(status.requestId!, false),
                      child: const Text('Reject'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: busy ? null : () => onDecision(status.requestId!, true),
                      child: const Text('Approve'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HowItWorks extends StatelessWidget {
  const _HowItWorks();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const steps = [
      (Icons.draw_outlined, 'Draw', 'Patient draws a clock at 11:10'),
      (Icons.memory_rounded, 'Score', 'MobileNetV3 rates it 0 – 5'),
      (Icons.insights_rounded, 'Explain', 'SHAP shows what drove the score'),
      (Icons.fact_check_outlined, 'Review', 'A clinician approves or corrects'),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('How ClockAI works', style: theme.textTheme.titleMedium),
            const SizedBox(height: 14),
            for (final (i, step) in steps.indexed) ...[
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(color: AppColors.cyan.withValues(alpha: 0.12), shape: BoxShape.circle),
                    child: Icon(step.$1, size: 19, color: AppColors.cyan),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: '${step.$2}  ', style: const TextStyle(fontWeight: FontWeight.w700)),
                        TextSpan(text: step.$3, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                      ]),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
              if (i < steps.length - 1) const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    );
  }
}

/// "Today, 14:32" / "Yesterday, 09:10" / "12 Mar, 16:05".
String formatRelative(DateTime date) {
  final local = date.toLocal();
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(local.year, local.month, local.day);
  final time = '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  if (day == today) return 'Today, $time';
  if (day == today.subtract(const Duration(days: 1))) return 'Yesterday, $time';
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${local.day} ${months[local.month - 1]}, $time';
}
