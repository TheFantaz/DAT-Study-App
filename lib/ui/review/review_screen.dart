import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../logic/review_controller.dart';
import '../../models/question.dart';
import '../widgets/answer_choice_button.dart';
import '../widgets/question_views.dart';

/// Untimed review: answer, then reveal the correct answer + explanation.
class ReviewScreen extends ConsumerWidget {
  const ReviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final review = ref.watch(reviewControllerProvider);
    final theme = Theme.of(context);

    final question = review.currentQuestion;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          context.go('/');
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Review'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            tooltip: 'Back to home',
            onPressed: () => context.go('/'),
          ),
        ),
        body: SafeArea(
          child: question == null
              ? const _ReviewDone()
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LinearProgressIndicator(
                        value:
                            (review.currentIndex + 1) / review.questions.length,
                        minHeight: 6,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${review.currentIndex + 1} of ${review.questions.length}',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 16),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                                color: theme.colorScheme.outlineVariant),
                          ),
                          child: questionPromptView(
                            context,
                            question,
                            size: 220,
                            highlightAnswer: review.isRevealed,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        questionPromptInstruction(question),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 12),
                      QuestionAnswerGrid(
                        question: question,
                        enabled: !review.isRevealed,
                        stateFor: (i) => _stateFor(review, question, i),
                        onAnswer: (i) => ref
                            .read(reviewControllerProvider.notifier)
                            .answer(i),
                        figureSize: 130,
                      ),
                      if (review.isRevealed) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Explanation',
                                style: theme.textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 8),
                              Text(question.explanation),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () => ref
                              .read(reviewControllerProvider.notifier)
                              .next(),
                          child: Text(review.isLastQuestion ? 'Done' : 'Next'),
                        ),
                      ],
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  ChoiceVisualState _stateFor(ReviewState review, Question question, int index) {
    if (!review.isRevealed) return ChoiceVisualState.normal;
    final correctIndex = question.correctAnswerIndex;
    if (index == correctIndex) return ChoiceVisualState.correct;
    if (index == review.selectedIndex) return ChoiceVisualState.wrong;
    return ChoiceVisualState.dimmed;
  }
}

class _ReviewDone extends StatelessWidget {
  const _ReviewDone();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.celebration, size: 64),
          const SizedBox(height: 16),
          Text('Review complete!',
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => context.go('/'),
            child: const Text('Back to home'),
          ),
        ],
      ),
    );
  }
}
