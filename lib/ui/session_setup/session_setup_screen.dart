import 'package:flutter/material.dart';

const List<int> kDurationsSeconds = [90, 180, 300, 600, 900, 1200];

String formatDurationLabel(int seconds) {
  final minutes = seconds ~/ 60;
  final remainder = seconds % 60;
  if (remainder == 0) return '$minutes min';
  return '$minutes:${remainder.toString().padLeft(2, '0')}';
}

/// Shows a dismissible popup to choose a timed practice session duration.
///
/// Returns the selected duration in seconds, or `null` if dismissed (by
/// tapping outside, pressing back/Escape, or tapping Cancel).
Future<int?> showDurationSetupDialog(
  BuildContext context, {
  required String categoryLabel,
  required IconData categoryIcon,
}) {
  return showDialog<int>(
    context: context,
    barrierDismissible: true,
    builder: (_) => DurationSetupDialog(
      categoryLabel: categoryLabel,
      categoryIcon: categoryIcon,
    ),
  );
}

class DurationSetupDialog extends StatefulWidget {
  final String categoryLabel;
  final IconData categoryIcon;

  const DurationSetupDialog({
    super.key,
    required this.categoryLabel,
    required this.categoryIcon,
  });

  @override
  State<DurationSetupDialog> createState() => _DurationSetupDialogState();
}

class _DurationSetupDialogState extends State<DurationSetupDialog> {
  int _durationSeconds = 300;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return AlertDialog(
      title: Row(
        children: [
          Icon(widget.categoryIcon, color: scheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(widget.categoryLabel),
                Text(
                  'Timed practice',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Choose duration',
            style: theme.textTheme.titleSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final s in kDurationsSeconds)
                ChoiceChip(
                  label: Text(formatDurationLabel(s)),
                  selected: _durationSeconds == s,
                  onSelected: (_) => setState(() => _durationSeconds = s),
                ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_durationSeconds),
          child: const Text('Start'),
        ),
      ],
    );
  }
}
