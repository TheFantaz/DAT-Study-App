import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../logic/progress_providers.dart';
import '../../logic/review_controller.dart';

/// The practice types offered at startup, in the order shown.
class PracticeType {
  final String type;
  final String label;
  final IconData icon;

  const PracticeType(this.type, this.label, this.icon);
}

const List<PracticeType> kPracticeTypes = [
  PracticeType('visual_match', 'Rotated Cubes', Icons.view_in_ar),
  PracticeType('angle_ranking', 'Angles', Icons.architecture),
];

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String _selectedType = kPracticeTypes.first.type;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final streak = ref.watch(currentStreakProvider);
    final dueAsync = ref.watch(dueQuestionsProvider);
    final (seen, correct) = ref.watch(lifetimeStatsProvider);
    final dueCount = dueAsync.valueOrNull?.length ?? 0;

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - 48,
              ),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 24),
                    Text(
                      'DAT Study',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Quant + Visual',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 32),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            _Stat(
                              icon: Icons.local_fire_department,
                              value: '$streak',
                              label: 'day streak',
                            ),
                            _Stat(
                              icon: Icons.check_circle_outline,
                              value: seen == 0
                                  ? '—'
                                  : '${(correct / seen * 100).round()}%',
                              label: 'accuracy',
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'What do you want to practice?',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    for (final option in kPracticeTypes)
                      _TypeChoiceTile(
                        option: option,
                        selected: option.type == _selectedType,
                        onTap: () =>
                            setState(() => _selectedType = option.type),
                      ),
                    if (dueCount > 0) ...[
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        onPressed: () {
                          final due = dueAsync.valueOrNull ?? const [];
                          ref.read(reviewControllerProvider.notifier).start(due);
                          context.go('/review');
                        },
                        icon: const Icon(Icons.autorenew),
                        label: Text('Review due ($dueCount)'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ],
                    const Spacer(),
                    FilledButton.icon(
                      onPressed: () =>
                          context.go('/setup', extra: _selectedType),
                      icon: const Icon(Icons.play_arrow),
                      label: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child:
                            Text('Start Practice', style: TextStyle(fontSize: 18)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TypeChoiceTile extends StatelessWidget {
  final PracticeType option;
  final bool selected;
  final VoidCallback onTap;

  const _TypeChoiceTile({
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
              Text(option.label,
                  style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              if (selected) Icon(Icons.check_circle, color: scheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;

  const _Stat({required this.icon, required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Icon(icon, color: theme.colorScheme.primary, size: 28),
        const SizedBox(height: 4),
        Text(value,
            style: theme.textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold)),
        Text(label,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ],
    );
  }
}
