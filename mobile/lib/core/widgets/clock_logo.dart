import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// ClockAI brand mark: a clock face showing 11:10 (the time asked in the CDT).
///
/// [progress] animates the hands from 12:00 (0.0) to 11:10 (1.0).
class ClockLogo extends StatelessWidget {
  const ClockLogo({
    super.key,
    this.size = 56,
    this.progress = 1,
    this.onDark = false,
  });

  final double size;
  final double progress;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _ClockPainter(progress: progress, onDark: onDark)),
    );
  }
}

class _ClockPainter extends CustomPainter {
  _ClockPainter({required this.progress, required this.onDark});

  final double progress;
  final bool onDark;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final face = onDark ? Colors.white : AppColors.navy;

    // Gradient ring
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.14
      ..shader = const SweepGradient(
        colors: [AppColors.cyan, Color(0xFF4FD1E5), AppColors.cyan],
      ).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(c, r * 0.86, ring);

    // Hour ticks at 12 / 3 / 6 / 9
    final tick = Paint()
      ..color = face.withValues(alpha: 0.75)
      ..strokeWidth = r * 0.07
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 4; i++) {
      final a = i * math.pi / 2;
      final dir = Offset(math.sin(a), -math.cos(a));
      canvas.drawLine(c + dir * r * 0.58, c + dir * r * 0.68, tick);
    }

    // Hands: animate from 12:00 to 11:10
    final t = Curves.easeOutBack.transform(progress.clamp(0.0, 1.0));
    final hourAngle = -t * (50 / 360) * 2 * math.pi;      // toward ~11 (-50°)
    final minuteAngle = t * (60 / 360) * 2 * math.pi;     // toward 2 (60°)
    final hand = Paint()
      ..color = face
      ..strokeCap = StrokeCap.round;
    Offset tip(double angle, double len) => c + Offset(math.sin(angle), -math.cos(angle)) * len;
    canvas.drawLine(c, tip(hourAngle, r * 0.38), hand..strokeWidth = r * 0.13);
    canvas.drawLine(c, tip(minuteAngle, r * 0.54), hand..strokeWidth = r * 0.10);
    canvas.drawCircle(c, r * 0.09, Paint()..color = AppColors.cyan);
  }

  @override
  bool shouldRepaint(covariant _ClockPainter old) => old.progress != progress || old.onDark != onDark;
}

/// Logo + wordmark.
class ClockAiWordmark extends StatelessWidget {
  const ClockAiWordmark({super.key, this.onDark = false, this.size = 34});

  final bool onDark;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = onDark ? Colors.white : Theme.of(context).colorScheme.onSurface;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClockLogo(size: size, onDark: onDark),
        SizedBox(width: size * 0.3),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: 'Clock', style: TextStyle(color: color)),
              const TextSpan(text: 'AI', style: TextStyle(color: AppColors.cyan)),
            ],
          ),
          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: size * 0.62, fontWeight: FontWeight.w800),
        ),
      ],
    );
  }
}
