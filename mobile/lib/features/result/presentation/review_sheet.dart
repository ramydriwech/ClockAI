import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

class ReviewInput {
  const ReviewInput({required this.score, required this.reason});

  final int score;
  final String reason;
}

/// Bottom sheet where a clinician enters the correct CDT score and a justification.
Future<ReviewInput?> showReviewSheet(
  BuildContext context, {
  required int predicted,
  required int initialScore,
  String? initialReason,
  bool editing = false,
}) {
  return showModalBottomSheet<ReviewInput>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _ReviewSheet(
      predicted: predicted,
      initialScore: initialScore,
      initialReason: initialReason ?? '',
      editing: editing,
    ),
  );
}

class _ReviewSheet extends StatefulWidget {
  const _ReviewSheet({required this.predicted, required this.initialScore, required this.initialReason, required this.editing});

  final int predicted;
  final int initialScore;
  final String initialReason;
  final bool editing;

  @override
  State<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<_ReviewSheet> {
  late int _score = widget.initialScore;
  late final _reason = TextEditingController(text: widget.initialReason);
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _submit() {
    if (_reason.text.trim().isEmpty) {
      setState(() => _error = 'Add a short clinical justification');
      return;
    }
    Navigator.of(context).pop(ReviewInput(score: _score, reason: _reason.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.editing ? 'Edit correction' : 'Correct the AI score', style: theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(
                'The AI predicted ${widget.predicted} · ${Severity.label(widget.predicted)}. Select the score you assign.',
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  for (var s = 0; s <= 5; s++) ...[
                    Expanded(child: _ScoreOption(score: s, selected: s == _score, onTap: () => setState(() => _score = s))),
                    if (s < 5) const SizedBox(width: 6),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Center(
                child: Text(
                  Severity.label(_score),
                  style: theme.textTheme.titleSmall?.copyWith(color: AppColors.forScore(_score)),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _reason,
                maxLines: 4,
                minLines: 3,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => _error == null ? null : setState(() => _error = null),
                decoration: InputDecoration(
                  labelText: 'Clinical justification',
                  hintText: 'e.g. Hands point to 11 and 2 but numbers are crowded on the right side.',
                  alignLabelWithHint: true,
                  errorText: _error,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.save_outlined),
                label: Text(widget.editing ? 'Save changes' : 'Submit correction'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScoreOption extends StatelessWidget {
  const _ScoreOption({required this.score, required this.selected, required this.onTap});

  final int score;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = AppColors.forScore(score);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      height: 54,
      decoration: BoxDecoration(
        color: selected ? color : color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color, width: selected ? 2 : 1),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Center(
            child: Text(
              '$score',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(color: selected ? Colors.white : color),
            ),
          ),
        ),
      ),
    );
  }
}
