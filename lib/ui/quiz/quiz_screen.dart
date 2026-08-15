import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../logic/providers.dart';
import '../../logic/session_controller.dart';
import '../widgets/answer_choice_button.dart';
import '../widgets/question_views.dart';
import '../widgets/timer_bar.dart';

class QuizScreen extends ConsumerStatefulWidget {
  final SessionConfig config;

  const QuizScreen({super.key, required this.config});

  @override
  ConsumerState<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends ConsumerState<QuizScreen> {
  bool _started = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    final all = await ref.read(questionsProvider.future);
    if (!mounted) return;
    final pool = all.where((q) => q.type == widget.config.type).toList();
    ref.read(sessionControllerProvider.notifier).start(
          type: widget.config.type,
          seconds: widget.config.seconds,
          pool: pool,
        );
    setState(() => _started = true);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider);

    ref.listen(sessionControllerProvider, (prev, next) {
      if (next.status == SessionStatus.finished &&
          prev?.status != SessionStatus.finished) {
        context.go('/summary');
      }
    });

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          ref.read(sessionControllerProvider.notifier).cancel();
          context.go('/');
        }
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('Practice'),
          actions: [
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'End session',
              onPressed: () {
                ref.read(sessionControllerProvider.notifier).cancel();
                context.go('/');
              },
            ),
          ],
        ),
        body: session.currentQuestion == null && _started
            ? const _EmptyPool()
            : _buildQuiz(context, session),
      ),
    );
  }

  Widget _buildQuiz(BuildContext context, SessionState session) {
    final question = session.currentQuestion;
    if (question == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final theme = Theme.of(context);
    final selectedIndex = session.selectedIndex;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TimerBar(
              remainingSeconds: session.remainingSeconds,
              totalSeconds: session.targetSeconds,
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Question ${session.currentIndex + 1} of ${session.queue.length}',
                  style: theme.textTheme.bodyMedium,
                ),
                Text(
                  'Correct: ${session.correctCount}',
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Center(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                child: questionPromptView(question, size: 220),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Which figure matches the prompt, just rotated?',
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.05,
              children: [
                for (var i = 0; i < question.choiceCount; i++)
                  AnswerChoiceButton(
                    label: choiceLabel(i),
                    state: _stateFor(session, i),
                    enabled: selectedIndex == null,
                    onTap: () =>
                        ref.read(sessionControllerProvider.notifier).answer(i),
                    child: questionChoiceView(question, i, size: 140),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  ChoiceVisualState _stateFor(SessionState session, int index) {
    final selected = session.selectedIndex;
    if (selected == null) return ChoiceVisualState.normal;
    if (selected == index) {
      return session.lastAnswerCorrect
          ? ChoiceVisualState.correct
          : ChoiceVisualState.wrong;
    }
    return ChoiceVisualState.normal;
  }
}

class _EmptyPool extends StatelessWidget {
  const _EmptyPool();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('No questions available for this category yet.'),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => context.go('/'),
              child: const Text('Back to home'),
            ),
          ],
        ),
      ),
    );
  }
}
