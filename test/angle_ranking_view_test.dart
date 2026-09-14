import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dat_study_app/logic/providers.dart';
import 'package:dat_study_app/main.dart';
import 'package:dat_study_app/models/question.dart';
import 'package:dat_study_app/ui/widgets/angle_figure_view.dart';
import 'package:dat_study_app/ui/widgets/answer_choice_button.dart';
import 'package:dat_study_app/ui/widgets/question_views.dart';

import 'test_helpers.dart';

Question _angleQuestion({bool sharedLines = true}) {
  // Angles: label 1 = 40°, 2 = 25°, 3 = 33°, 4 = 52°.
  return Question(
    id: 'ar-test',
    type: 'angle_ranking',
    difficulty: 2,
    tags: const ['angles', 'ranking'],
    explanation: 'Rank the angles. Correct order: 2-3-1-4.',
    payload: AngleRankingPayload(
      angles: const [40, 25, 33, 52],
      sharedLines: sharedLines,
      choices: const ['2-3-1-4', '1-2-3-4', '2-1-3-4', '3-2-1-4'],
      correctIndex: 0,
    ),
  );
}

/// Builds [child] inside the widget tree so it receives a live BuildContext.
Widget _inTree(Widget Function(BuildContext context) child) => Builder(
      builder: (context) => child(context),
    );

void main() {
  // Real async IO (Hive) must happen outside testWidgets' FakeAsync zone,
  // otherwise the futures never complete and the test hangs.
  setUpAll(initTestHive);

  testWidgets('separate-wedge prompt shows four labeled angles',
      (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: _inTree((context) =>
              questionPromptView(context, _angleQuestion(sharedLines: false))),
        ),
      ),
    ));

    expect(find.byType(AngleWedgeView), findsNWidgets(4));
    // Labels 1-4 are rendered as widgets under each wedge.
    for (final label in ['1', '2', '3', '4']) {
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('debug answers are shown small and upside down',
      (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: _inTree(
              (context) => questionPromptView(context, _angleQuestion())),
        ),
      ),
    ));

    // The correct ranking and each angle measure are displayed as debug text.
    final answerText = find.text('ANSWER: 2-3-1-4');
    expect(answerText, findsOneWidget);
    expect(find.text('1: 40°'), findsOneWidget);
    expect(find.text('2: 25°'), findsOneWidget);

    // The answer text is wrapped in a 180° rotation (upside down).
    final transform = tester.widget<Transform>(
      find.ancestor(of: answerText, matching: find.byType(Transform)).first,
    );
    expect(transform.transform.entry(0, 0), closeTo(-1.0, 1e-6),
        reason: 'debug answer must be rotated 180°');
  });

  testWidgets('answer choices render the permutation text',
      (WidgetTester tester) async {
    final question = _angleQuestion();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            for (var i = 0; i < question.choiceCount; i++)
              _inTree((context) => questionChoiceView(context, question, i)),
          ],
        ),
      ),
    ));

    for (final choice in (question.payload as AngleRankingPayload).choices) {
      expect(find.text(choice), findsOneWidget);
    }
  });

  testWidgets('full quiz flow: angle ranking category is playable',
      (WidgetTester tester) async {
    final q1 = _angleQuestion();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          questionsProvider.overrideWith((ref) async => [q1]),
        ],
        child: const DatStudyApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Home: choose what to practice right at startup, then start.
    expect(find.text('Rotated Cubes'), findsOneWidget);
    expect(find.text('Angles'), findsOneWidget);
    await tester.tap(find.text('Angles'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start Practice'));
    await tester.pumpAndSettle();
    // Setup opens with the chosen type preselected.
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();

    // The type-specific instruction and the permutation choices appear.
    expect(find.text('Rank the four angles from smallest to largest.'),
        findsOneWidget);
    expect(find.byType(AnswerChoiceButton), findsNWidgets(4));
    for (final choice in (q1.payload as AngleRankingPayload).choices) {
      expect(find.text(choice), findsOneWidget);
    }

    // Answering the first choice (the correct one, index 0) completes cleanly.
    final firstChoice = find.byType(AnswerChoiceButton).first;
    await tester.ensureVisible(firstChoice);
    await tester.pumpAndSettle();
    await tester.tap(firstChoice);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Session Summary'), findsOneWidget);
  });
}
