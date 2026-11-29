import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Semicircular 0–5 CDT gauge: six coloured segments, the predicted one highlighted.
class ScoreGauge extends StatelessWidget {
  const ScoreGauge({super.key, required this.score, this.width = 240});

  final int score;
  final double width;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = AppColors.forScore(score);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) {
        return SizedBox(
          width: width,
          height: width * 0.62,
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _GaugePainter(
                    score: score,
                    progress: t,
                    track: theme.colorScheme.surfaceContainerHighest,
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.only(bottom: width * 0.02),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: '$score', style: TextStyle(color: color)),
                          TextSpan(
                            text: ' / 5',
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      style: theme.textTheme.displaySmall?.copyWith(fontSize: width * 0.2, height: 1),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'CDT score',
                      style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({required this.score, required this.progress, required this.track});

  final int score;
  final double progress;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.075;
    final radius = size.width / 2 - stroke;
    final center = Offset(size.width / 2, size.height - stroke * 0.2);
    final rect = Rect.fromCircle(center: center, radius: radius);
    const gap = 0.045;
    const segment = math.pi / 6;

    for (var i = 0; i < 6; i++) {
      final start = math.pi + i * segment + gap / 2;
      final active = i == score;
      final visible = i <= score ? (progress * 6 - i).clamp(0.0, 1.0) : 0.0;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = active ? stroke * 1.25 : stroke;
      // background track
      canvas.drawArc(rect, start, segment - gap, false, paint..color = track);
      // coloured fill
      if (visible > 0) {
        final color = AppColors.severity[i].withValues(alpha: active ? 1 : 0.38);
        canvas.drawArc(rect, start, (segment - gap) * visible, false, paint..color = color);
      }
    }

    // Marker on the predicted segment
    if (progress > 0.95) {
      final angle = math.pi + (score + 0.5) * segment;
      final pos = center + Offset(math.cos(angle), math.sin(angle)) * radius;
      canvas.drawCircle(pos, stroke * 0.42, Paint()..color = Colors.white);
      canvas.drawCircle(pos, stroke * 0.26, Paint()..color = AppColors.forScore(score));
    }
  }

  @override
  bool shouldRepaint(covariant _GaugePainter old) => old.progress != progress || old.score != score;
}
