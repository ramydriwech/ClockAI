import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_router.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/score_gauge.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/scan_models.dart';
import '../data/scan_repository.dart';
import 'analysis_progress.dart';
import 'review_sheet.dart';

class ResultScreen extends ConsumerStatefulWidget {
  /// Analyse a freshly captured / picked image.
  const ResultScreen.upload({super.key, required UploadPayload this.payload}) : scanId = null;

  /// Open a saved scan from history or the team database.
  const ResultScreen.saved({super.key, required String this.scanId}) : payload = null;

  static const String analysisRoutePath = '/analysis';
  static const String scanRoutePath = '/scan';

  final UploadPayload? payload;
  final String? scanId;

  @override
  ConsumerState<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends ConsumerState<ResultScreen> {
  ScanResult? _result;
  String? _error;
  bool _busy = false;
  bool _showAttention = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
      _result = null;
    });
    try {
      final repo = ref.read(scanRepositoryProvider);
      final payload = widget.payload;
      final result = payload != null
          ? await repo.uploadScan(payload.bytes, payload.fileName)
          : await repo.fetchScanDetail(widget.scanId!);
      if (payload != null) ref.invalidate(historyProvider);
      if (mounted) setState(() => _result = result);
    } catch (error) {
      if (mounted) setState(() => _error = extractApiError(error));
    }
  }

  Future<void> _approve() async {
    final result = _result!;
    await _run(() async {
      await ref.read(scanRepositoryProvider).submitFeedback(scanId: result.scanId, status: 'approved');
      setState(() => _result = result.copyWith(status: 'approved', doctorReviewed: true));
      _snack('Result approved.');
    });
  }

  Future<void> _correct({required bool editing}) async {
    final result = _result!;
    final review = await showReviewSheet(
      context,
      predicted: result.modelPredictedClass,
      initialScore: result.doctorCorrectClass ?? result.modelPredictedClass,
      initialReason: result.reason,
      editing: editing,
    );
    if (review == null) return;
    await _run(() async {
      final repo = ref.read(scanRepositoryProvider);
      if (editing) {
        await repo.submitCorrection(scanId: result.scanId, doctorCorrectClass: review.score, reason: review.reason);
      } else {
        await repo.submitFeedback(
          scanId: result.scanId,
          status: 'rejected',
          doctorCorrectClass: review.score,
          reason: review.reason,
        );
      }
      setState(() => _result = result.copyWith(
            status: 'rejected',
            doctorReviewed: true,
            doctorCorrectClass: review.score,
            reason: review.reason,
          ));
      _snack('Correction saved — it will feed the next model update.');
    });
  }

  Future<void> _share() async {
    await _run(() async {
      await ref.read(scanRepositoryProvider).shareScan(_result!.scanId);
      ref.invalidate(sharedScansProvider);
      _snack('Shared with the team database.');
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(historyProvider);
    } catch (error) {
      _snack(extractApiError(error));
    }
    if (mounted) setState(() => _busy = false);
  }

  void _snack(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final role = ref.watch(authControllerProvider).valueOrNull?.role ?? 'regular';

    if (result == null && _error == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Analysis')),
        body: widget.payload != null
            ? AnalysisProgress(imageBytes: widget.payload!.bytes)
            : const Center(child: CircularProgressIndicator()),
      );
    }
    if (result == null) {
      return Scaffold(appBar: AppBar(title: const Text('Analysis')), body: ErrorState(message: _error!, onRetry: _load));
    }

    final canReview = role == 'admin' || (role == 'doctor' && result.source != 'shared');
    final canShare = result.source != 'shared';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Screening result'),
        actions: [
          if (canShare)
            IconButton(
              tooltip: 'Share with team',
              onPressed: _busy ? null : _share,
              icon: const Icon(Icons.group_add_outlined),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
        children: [
          _VisualCard(
            result: result,
            showAttention: _showAttention,
            onToggle: (value) => setState(() => _showAttention = value),
          ),
          const SizedBox(height: 14),
          _ScoreCard(result: result),
          const SizedBox(height: 14),
          if (result.modelProbabilities != null && result.modelProbabilities!.length == 6) ...[
            _ProbabilitiesCard(probabilities: result.modelProbabilities!, predicted: result.modelPredictedClass),
            const SizedBox(height: 14),
          ],
          _ExplanationCard(result: result, onShowAttention: () => setState(() => _showAttention = true)),
          const SizedBox(height: 14),
          _ReviewCard(
            result: result,
            canReview: canReview,
            busy: _busy,
            onApprove: _approve,
            onCorrect: () => _correct(editing: false),
            onEdit: () => _correct(editing: true),
          ),
          const SizedBox(height: 18),
          Text(
            'ClockAI is a research prototype that supports — and never replaces — clinical judgement.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _VisualCard extends StatelessWidget {
  const _VisualCard({required this.result, required this.showAttention, required this.onToggle});

  final ScanResult result;
  final bool showAttention;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasShap = (result.shapImageUrl ?? '').isNotEmpty;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: Colors.white),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: KeyedSubtree(
                    key: ValueKey(showAttention && hasShap),
                    child: ScanImage(
                      url: showAttention && hasShap ? result.shapImageUrl! : result.imageUrl,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                if (result.photoNormalized && !showAttention)
                  const Positioned(
                    left: 12,
                    top: 12,
                    child: Pill(label: 'Photo normalised', color: AppColors.info, icon: Icons.auto_fix_high_rounded, filled: true),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: [
                    const ButtonSegment(value: false, icon: Icon(Icons.draw_outlined), label: Text('Drawing')),
                    ButtonSegment(
                      value: true,
                      enabled: hasShap,
                      icon: const Icon(Icons.insights_rounded),
                      label: const Text('AI attention'),
                    ),
                  ],
                  selected: {showAttention && hasShap},
                  onSelectionChanged: (v) => onToggle(v.first),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  child: showAttention && hasShap
                      ? Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const _LegendDot(color: AppColors.shapSupport),
                              Text(' supports the score', style: theme.textTheme.bodySmall),
                              const SizedBox(width: 18),
                              const _LegendDot(color: AppColors.shapContradict),
                              Text(' argues against it', style: theme.textTheme.bodySmall),
                            ],
                          ),
                        )
                      : const SizedBox(width: double.infinity),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) =>
      Container(width: 12, height: 12, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({required this.result});

  final ScanResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final score = result.modelPredictedClass;
    final color = AppColors.forScore(score);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
        child: Column(
          children: [
            ScoreGauge(score: score),
            const SizedBox(height: 14),
            Text(Severity.label(score), style: theme.textTheme.headlineSmall?.copyWith(color: color)),
            const SizedBox(height: 6),
            Text(
              result.clinicalMeaning,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Text('Model confidence', style: theme.textTheme.labelLarge),
                const Spacer(),
                Text('${(result.modelConfidence * 100).toStringAsFixed(1)}%', style: theme.textTheme.titleSmall),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(value: result.modelConfidence, minHeight: 8, color: color),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProbabilitiesCard extends StatelessWidget {
  const _ProbabilitiesCard({required this.probabilities, required this.predicted});

  final List<double> probabilities;
  final int predicted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SectionCard(
      title: 'Score probabilities',
      icon: Icons.bar_chart_rounded,
      child: Column(
        children: [
          for (var s = 5; s >= 0; s--) ...[
            Row(
              children: [
                SizedBox(
                  width: 98,
                  child: Text(
                    '$s · ${Severity.short(s)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: s == predicted ? FontWeight.w800 : FontWeight.w500,
                      color: s == predicted ? theme.colorScheme.onSurface : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Expanded(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: probabilities[s]),
                    duration: const Duration(milliseconds: 700),
                    curve: Curves.easeOutCubic,
                    builder: (context, v, _) => ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: v,
                        minHeight: 10,
                        color: AppColors.forScore(s).withValues(alpha: s == predicted ? 1 : 0.55),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 52,
                  child: Text(
                    '${(probabilities[s] * 100).toStringAsFixed(1)}%',
                    textAlign: TextAlign.right,
                    style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            if (s > 0) const SizedBox(height: 9),
          ],
        ],
      ),
    );
  }
}

class _ExplanationCard extends StatelessWidget {
  const _ExplanationCard({required this.result, required this.onShowAttention});

  final ScanResult result;
  final VoidCallback onShowAttention;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final region = result.focusLabel;
    final support = result.supportRatio;
    return SectionCard(
      title: 'Why this score?',
      icon: Icons.insights_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(result.shapSummary, style: theme.textTheme.bodyMedium?.copyWith(height: 1.45)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (region != null) Pill(label: 'Focus: $region', color: AppColors.cyan, icon: Icons.center_focus_strong_rounded),
              if (support != null)
                Pill(label: '${(support * 100).round()}% supporting', color: AppColors.shapSupport, icon: Icons.thumb_up_alt_outlined),
              Pill(
                label: 'SHAP',
                color: Theme.of(context).brightness == Brightness.dark ? AppColors.cyan : AppColors.navy,
                icon: Icons.functions_rounded,
              ),
            ],
          ),
          if ((result.shapImageUrl ?? '').isNotEmpty) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onShowAttention,
                icon: const Icon(Icons.visibility_outlined),
                label: const Text('Show on the drawing'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({
    required this.result,
    required this.canReview,
    required this.busy,
    required this.onApprove,
    required this.onCorrect,
    required this.onEdit,
  });

  final ScanResult result;
  final bool canReview;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onCorrect;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = result.reviewState;
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return SectionCard(
      title: 'Clinician review',
      icon: Icons.fact_check_outlined,
      trailing: ReviewPill(state: state),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          switch (state) {
            ReviewState.awaiting => Text(
                canReview
                    ? 'Confirm the AI score, or correct it — corrections are collected to fine-tune the model.'
                    : 'A doctor has not reviewed this screening yet.',
                style: muted,
              ),
            ReviewState.approved => Text('A clinician confirmed the AI score.', style: muted),
            ReviewState.corrected => Row(
                children: [
                  ScoreBadge(score: result.doctorCorrectClass ?? result.modelPredictedClass, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Corrected to ${result.doctorCorrectClass} · ${Severity.label(result.doctorCorrectClass ?? 0)}',
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                ],
              ),
          },
          if ((result.reason ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.sticky_note_2_outlined, size: 18, color: theme.colorScheme.onSurfaceVariant),
                  const SizedBox(width: 8),
                  Expanded(child: Text(result.reason!.trim(), style: theme.textTheme.bodyMedium)),
                ],
              ),
            ),
          ],
          if (canReview) ...[
            const SizedBox(height: 16),
            if (state == ReviewState.awaiting)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                      onPressed: busy ? null : onCorrect,
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Correct'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: AppColors.success, foregroundColor: Colors.white),
                      onPressed: busy ? null : onApprove,
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('Approve'),
                    ),
                  ),
                ],
              )
            else
              OutlinedButton.icon(
                onPressed: busy ? null : (state == ReviewState.corrected ? onEdit : onCorrect),
                icon: const Icon(Icons.edit_outlined),
                label: Text(state == ReviewState.corrected ? 'Edit correction' : 'Correct the score'),
              ),
          ],
        ],
      ),
    );
  }
}
