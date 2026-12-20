import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../logic/session_controller.dart';

/// A selectable question category. Adding Math later is a one-line entry here.
class CategoryOption {
  final String type;
  final String label;
  final IconData icon;

  const CategoryOption(this.type, this.label, this.icon);
}

/// The question types the user can practice; each maps to a bundled content
/// file via [type].
const List<CategoryOption> kCategoryOptions = [
  CategoryOption('visual_match', 'Rotated Cubes', Icons.view_in_ar),
  CategoryOption('angle_ranking', 'Angles', Icons.architecture),
  // CategoryOption('math', 'Math', Icons.calculate), // Phase 6
  // CategoryOption('mixed', 'Mixed', Icons.shuffle), // Phase 6
];

const List<int> kDurationsSeconds = [90, 180, 300, 600, 900, 1200];

String formatDurationLabel(int seconds) {
  final minutes = seconds ~/ 60;
  final remainder = seconds % 60;
  if (remainder == 0) return '$minutes min';
  return '$minutes:${remainder.toString().padLeft(2, '0')}';
}

class SessionSetupScreen extends StatefulWidget {
  /// The type preselected on the home screen (e.g. 'visual_match'), or null
  /// to default to the first category.
  final String? initialType;

  const SessionSetupScreen({super.key, this.initialType});

  @override
  State<SessionSetupScreen> createState() => _SessionSetupScreenState();
}

class _SessionSetupScreenState extends State<SessionSetupScreen> {
  late int _categoryIndex;
  int _durationSeconds = 300;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialType;
    _categoryIndex = initial == null
        ? 0
        : kCategoryOptions.indexWhere((c) => c.type == initial);
    if (_categoryIndex < 0) _categoryIndex = 0;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Practice Session')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Category', style: theme.textTheme.titleMedium),
              const SizedBox(height: 12),
              for (var i = 0; i < kCategoryOptions.length; i++)
                _CategoryTile(
                  option: kCategoryOptions[i],
                  selected: i == _categoryIndex,
                  onTap: () => setState(() => _categoryIndex = i),
                ),
              const SizedBox(height: 24),
              Text('Duration', style: theme.textTheme.titleMedium),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final s in kDurationsSeconds)
                    ChoiceChip(
                      label: Text(formatDurationLabel(s)),
                      selected: _durationSeconds == s,
                      onSelected: (_) => setState(() => _durationSeconds = s),
                    ),
                ],
              ),
              const Spacer(),
              FilledButton(
                onPressed: () {
                  final category = kCategoryOptions[_categoryIndex];
                  context.go(
                    '/quiz',
                    extra: SessionConfig(
                      type: category.type,
                      seconds: _durationSeconds,
                    ),
                  );
                },
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: const Text('Start', style: TextStyle(fontSize: 18)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  final CategoryOption option;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryTile({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: selected ? scheme.primaryContainer : scheme.surface,
            border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant,
              width: 2,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(option.icon,
                  color: selected ? scheme.primary : scheme.onSurfaceVariant),
              const SizedBox(width: 16),
              Text(option.label, style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              if (selected)
                Icon(Icons.check_circle, color: scheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}
