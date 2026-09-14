import 'package:flutter/material.dart';

/// Visual state for an answer choice.
enum ChoiceVisualState {
  normal,
  correct, // flash green (quiz) or reveal-correct (review)
  wrong, // flash red (quiz) or selected-wrong (review)
  dimmed, // de-emphasized during review reveal
}

/// A tappable answer choice with an optional letter label. Wraps any child
/// (a cube figure for Visual Matching, plain text for Math).
class AnswerChoiceButton extends StatelessWidget {
  final Widget child;
  final String? label;

  /// Optional small chip (top-right, opposite [label]) describing the choice,
  /// e.g. the algorithm that produced a visual-match distractor. Debug-only
  /// callers should pass null in release builds.
  final String? caption;

  final ChoiceVisualState state;
  final VoidCallback? onTap;
  final bool enabled;

  const AnswerChoiceButton({
    super.key,
    required this.child,
    required this.state,
    this.label,
    this.caption,
    this.onTap,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Color borderColor = scheme.outlineVariant;
    Color fillColor = scheme.surface;
    Color labelColor = scheme.onSurfaceVariant;

    switch (state) {
      case ChoiceVisualState.normal:
        break;
      case ChoiceVisualState.correct:
        borderColor = Colors.green.shade600;
        fillColor = Colors.green.withValues(alpha: 0.12);
        labelColor = Colors.green.shade700;
      case ChoiceVisualState.wrong:
        borderColor = Colors.red.shade600;
        fillColor = Colors.red.withValues(alpha: 0.12);
        labelColor = Colors.red.shade700;
      case ChoiceVisualState.dimmed:
        fillColor = scheme.surfaceContainerLow;
        break;
    }

    final content = Opacity(
      opacity: state == ChoiceVisualState.dimmed ? 0.45 : 1.0,
      child: child,
    );

    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      decoration: BoxDecoration(
        color: fillColor,
        border: Border.all(color: borderColor, width: 2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            children: [
              Center(child: Padding(padding: const EdgeInsets.all(8), child: content)),
              if (label != null)
                Positioned(
                  top: 6,
                  left: 8,
                  child: Text(
                    label!,
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(color: labelColor, fontWeight: FontWeight.bold),
                  ),
                ),
              if (caption != null)
                Positioned(
                  top: 4,
                  right: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      caption!,
                      style: Theme.of(context)
                          .textTheme
                          .labelSmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
