import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../models/question.dart';
import 'angle_figure_view.dart';
import 'answer_choice_button.dart';
import 'cube_figure_view.dart';

/// Renders the prompt portion of a question, dispatching on payload type.
Widget questionPromptView(
  BuildContext context,
  Question question, {
  double size = 220,
}) {
  final payload = question.payload;
  if (payload is VisualMatchPayload) {
    return CubeFigureView(
      cubes: payload.baseCubes,
      rotation: payload.promptRotation,
      size: size,
    );
  }
  if (payload is AngleRankingPayload) {
    return _angleRankingPrompt(context, payload, size);
  }
  // Math (Phase 6) renders a text prompt here.
  return const SizedBox.shrink();
}

/// Renders a single answer choice (0-based [index]), dispatching on type.
Widget questionChoiceView(
  BuildContext context,
  Question question,
  int index, {
  double size = 150,
}) {
  final payload = question.payload;
  if (payload is VisualMatchPayload) {
    final choice = payload.choices[index];
    return CubeFigureView(
      cubes: choice.cubes,
      rotation: choice.rotation,
      size: size,
    );
  }
  if (payload is AngleRankingPayload) {
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          payload.choices[index],
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.bold,
                letterSpacing: 2,
              ),
        ),
      ),
    );
  }
  // Math (Phase 6) renders a text choice here.
  return const SizedBox.shrink();
}

/// Letter label for a choice index (A, B, C, D, ...).
String choiceLabel(int index) => String.fromCharCode(65 + index);

/// The one-line instruction shown above the answer grid, per question type.
String questionPromptInstruction(Question question) {
  switch (question.type) {
    case 'visual_match':
      return 'Which figure matches the prompt, just rotated?';
    case 'angle_ranking':
      return 'Rank the four angles from smallest to largest.';
    default:
      return '';
  }
}

/// Debug-only caption for the choice at [index]: which algorithm produced it
/// (e.g. "rotate", "flip", "remove", "shift").
///
/// Returns null in release builds (showing "rotate" on the correct box would
/// leak the answer to test takers) and for non-visual question types.
String? choiceAlgorithmCaption(Question question, int index) {
  if (!kDebugMode) return null;
  final payload = question.payload;
  if (payload is VisualMatchPayload) {
    return payload.choices[index].algorithm.label;
  }
  return null;
}

// --- Angle Ranking ----------------------------------------------------------

Widget _angleRankingPrompt(BuildContext context, AngleRankingPayload payload,
    double size) {
  final theme = Theme.of(context);

  // Four identical plain wedges in a 2x2 grid. Each wedge is a square sized
  // from half the available width (capped by [size]) so the figures are as
  // large as possible — especially on phones, where a 4-in-a-row layout
  // leaves each angle tiny.
  final figure = LayoutBuilder(
    builder: (context, constraints) {
      const spacing = 16.0;
      final perWedge = math.min(size, (constraints.maxWidth - spacing) / 2);
      Widget cell(int index) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AngleWedgeView(
                measure: payload.angles[index],
                rotation: payload.rotationFor(index + 1),
                size: perWedge,
              ),
              const SizedBox(height: 4),
              Text(
                '${index + 1}',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          );
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [cell(0), cell(1)],
          ),
          SizedBox(height: spacing),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [cell(2), cell(3)],
          ),
        ],
      );
    },
  );

  return Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      figure,
      if (kDebugMode) _angleRankingDebug(payload),
    ],
  );
}

/// Debug-only answers for Angle Ranking: every angle's measure and the correct
/// ranking, rendered small and upside down so a test taker glancing at the
/// screen is not spoiled while the developer can verify the question.
Widget _angleRankingDebug(AngleRankingPayload payload) {
  final style = const TextStyle(fontSize: 9, color: Colors.grey);
  final lines = <String>[
    for (var i = 0; i < payload.angles.length; i++)
      '${i + 1}: ${payload.angles[i].round()}°',
    'ANSWER: ${payload.correctRanking}',
  ];
  return Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final line in lines)
          Transform.rotate(
            angle: math.pi,
            child: Center(child: Text(line, style: style)),
          ),
      ],
    ),
  );
}

/// The answer grid for a question.
///
/// Angle Ranking gets four compact tiles in a row — its answers are short
/// number permutations, so huge figure cells would waste the screen — while
/// figure-based types keep the large 2x2 grid.
class QuestionAnswerGrid extends StatelessWidget {
  final Question question;
  final bool enabled;
  final ChoiceVisualState Function(int index) stateFor;
  final ValueChanged<int> onAnswer;

  /// Display size of the figure inside each cell (visual-match only).
  final double figureSize;

  const QuestionAnswerGrid({
    super.key,
    required this.question,
    required this.enabled,
    required this.stateFor,
    required this.onAnswer,
    this.figureSize = 140,
  });

  @override
  Widget build(BuildContext context) {
    if (question.payload is AngleRankingPayload) {
      return Row(
        children: [
          for (var i = 0; i < question.choiceCount; i++)
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(left: i == 0 ? 0 : 8),
                child: SizedBox(height: 96, child: _choiceButton(context, i)),
              ),
            ),
        ],
      );
    }
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.05,
      children: [
        for (var i = 0; i < question.choiceCount; i++) _choiceButton(context, i),
      ],
    );
  }

  Widget _choiceButton(BuildContext context, int index) => AnswerChoiceButton(
        label: choiceLabel(index),
        caption: choiceAlgorithmCaption(question, index),
        state: stateFor(index),
        enabled: enabled,
        onTap: () => onAnswer(index),
        child: questionChoiceView(context, question, index, size: figureSize),
      );
}
