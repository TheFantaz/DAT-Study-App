import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../logic/review_controller.dart';
import '../../logic/session_controller.dart';

class SessionSummaryScreen extends ConsumerWidget {
  const SessionSummaryScreen({super.key});

  String _format(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider);
    final theme = Theme.of(context);

    final total = session.totalAnswered;
    final correct = session.correctCount;
    final accuracy = total == 0 ? 0.0 : correct / total;

    Duration elapsed = Duration.zero;
    if (session.startedAt != null && session.finishedAt != null) {
      elapsed = session.finishedAt!.difference(session.startedAt!);
    }
    final minutes = elapsed.inSeconds / 60.0;
    final qpm = minutes <= 0 ? 0.0 : total / minutes;

    final missed = session.missedQuestions;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Session Summary'),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              Text(
                'Nice work!',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _BigStat(value: '$correct / $total', label: 'correct'),
                  _BigStat(
                    value: '${(accuracy * 100).round()}%',
                    label: 'accuracy',
                  ),
                  _BigStat(
                    value: qpm.toStringAsFixed(1),
                    label: 'per min',
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.timer_outlined),
                  title: const Text('Time used'),
                  trailing: Text(
                    _format(elapsed),
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const Spacer(),
              FilledButton.icon(
                onPressed: missed.isEmpty
                    ? null
                    : () {
                        ref
                            .read(reviewControllerProvider.notifier)
                            .start(missed);
                        context.go('/review');
                      },
                icon: const Icon(Icons.replay),
                label: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    missed.isEmpty
                        ? 'No questions missed'
                        : 'Review missed (${missed.length})',
                    style: const TextStyle(fontSize: 16),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => context.go('/'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: const Text('Back to home'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BigStat extends StatelessWidget {
  final String value;
  final String label;

  const _BigStat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(value,
            style: theme.textTheme.headlineMedium
                ?.copyWith(fontWeight: FontWeight.bold)),
        Text(label,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ],
    );
  }
}
