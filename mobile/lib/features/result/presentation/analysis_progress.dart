import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';

/// Shown while the backend scores and explains the drawing (a few seconds:
/// SHAP is the slow part). Steps advance on a timer; the last one stays active
/// until the response arrives.
class AnalysisProgress extends StatefulWidget {
  const AnalysisProgress({super.key, required this.imageBytes});

  final Uint8List imageBytes;

  @override
  State<AnalysisProgress> createState() => _AnalysisProgressState();
}

class _AnalysisProgressState extends State<AnalysisProgress> with SingleTickerProviderStateMixin {
  static const _steps = [
    (Icons.cloud_upload_outlined, 'Uploading drawing'),
    (Icons.auto_fix_high_rounded, 'Preparing the image'),
    (Icons.memory_rounded, 'Scoring with MobileNetV3'),
    (Icons.insights_rounded, 'Computing SHAP explanation'),
  ];

  late final AnimationController _scan =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat(reverse: true);
  late final Timer _timer;
  int _active = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 1300), (t) {
      if (_active < _steps.length - 1) setState(() => _active++);
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    _scan.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(28, 8, 28, 28),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: AspectRatio(
              aspectRatio: 1,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const ColoredBox(color: Colors.white),
                    Image.memory(widget.imageBytes, fit: BoxFit.contain),
                    AnimatedBuilder(
                      animation: _scan,
                      builder: (context, _) => Align(
                        alignment: Alignment(0, -1 + 2 * Curves.easeInOut.transform(_scan.value)),
                        child: Container(
                          height: 3,
                          decoration: BoxDecoration(
                            color: AppColors.cyan,
                            boxShadow: [BoxShadow(color: AppColors.cyan.withValues(alpha: 0.7), blurRadius: 16, spreadRadius: 4)],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 28),
        Text('Analysing the drawing…', textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
        const SizedBox(height: 6),
        Text(
          'This usually takes a few seconds.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 24),
        for (final (i, step) in _steps.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: 28,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: i < _active
                        ? const Icon(Icons.check_circle_rounded, color: AppColors.success, key: ValueKey('done'))
                        : i == _active
                            ? const Padding(
                                key: ValueKey('busy'),
                                padding: EdgeInsets.all(4),
                                child: CircularProgressIndicator(strokeWidth: 2.4),
                              )
                            : Icon(step.$1, color: theme.colorScheme.outline, key: const ValueKey('todo')),
                  ),
                ),
                const SizedBox(width: 14),
                Text(
                  step.$2,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: i == _active ? FontWeight.w700 : FontWeight.w500,
                    color: i > _active ? theme.colorScheme.onSurfaceVariant : theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
