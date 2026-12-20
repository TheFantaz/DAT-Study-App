import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dat_study_app/logic/generators/session_question_generator.dart';
import 'package:dat_study_app/logic/providers.dart';
import 'package:dat_study_app/logic/review_controller.dart';
import 'package:dat_study_app/main.dart';
import 'package:dat_study_app/models/question.dart';
import 'package:dat_study_app/ui/review/review_screen.dart';
import 'package:dat_study_app/ui/widgets/angle_figure_view.dart';
import 'package:dat_study_app/ui/widgets/answer_choice_button.dart';
import 'package:dat_study_app/ui/widgets/question_views.dart';

import 'test_helpers.dart';

class _FixedGenerator extends SessionQuestionGenerator {
  final List<Question> items;
  const _FixedGenerator(this.items);

  @override
  List<Question> generateSession({
    required String type,
    required int seconds,
    int? count,
  }) =>
      items.where((q) => q.type == type).toList();
}

Question _angleQuestion({
  bool sharedLines = false,
  List<double> rotations = const [15, 110, 215, 305],
  List<List<double>> rayLengths = const [
    [0.95, 0.70],
    [0.65, 1.00],
    [0.80, 0.60],
    [1.00, 0.85],
  ],
}) {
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
      rotations: rotations,
      rayLengths: rayLengths,
      choices: const ['2-3-1-4', '2-3-4-1', '3-2-1-4', '3-2-4-1'],
      correctIndex: 0,
    ),
  );
}

/// Builds [child] inside the widget tree so it receives a live BuildContext.
Widget _inTree(Widget Function(BuildContext context) child) => Builder(
      builder: (context) => child(context),
    );

void main() {
  setUpAll(initTestHive);

  testWidgets('separate-wedge prompt passes measures, rotations, and ray lengths',
      (WidgetTester tester) async {
    final q = _angleQuestion(sharedLines: false);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: _inTree((context) => questionPromptView(context, q)),
        ),
      ),
    ));

    final wedges = tester.widgetList<AngleWedgeView>(find.byType(AngleWedgeView)).toList();
    expect(wedges.length, 4);
    final payload = q.payload as AngleRankingPayload;
    for (var i = 0; i < 4; i++) {
      expect(wedges[i].measure, payload.angles[i]);
      expect(wedges[i].rotation, payload.rotations[i]);
      expect(wedges[i].ray1Scale, payload.rayLengths[i][0]);
      expect(wedges[i].ray2Scale, payload.rayLengths[i][1]);
      expect(find.text('${i + 1}'), findsOneWidget);
    }
  });

  testWidgets('sharedLines=true aligns all four wedges to rotation 0',
      (WidgetTester tester) async {
    final q = _angleQuestion(sharedLines: true);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: _inTree((context) => questionPromptView(context, q)),
        ),
      ),
    ));

    final wedges = tester.widgetList<AngleWedgeView>(find.byType(AngleWedgeView)).toList();
    expect(wedges.length, 4);
    for (final w in wedges) {
      expect(w.rotation, 0);
    }
  });

  testWidgets('all four answer choice buttons have identical width on 320px phone',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final q = _angleQuestion();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: QuestionAnswerGrid(
            question: q,
            enabled: true,
            stateFor: (_) => ChoiceVisualState.normal,
            onAnswer: (_) {},
          ),
        ),
      ),
    ));

    final buttons = find.byType(AnswerChoiceButton);
    expect(buttons, findsNWidgets(4));
    final widths = [
      for (var i = 0; i < 4; i++) tester.getSize(buttons.at(i)).width,
    ];
    for (final w in widths) {
      expect(w, closeTo(widths.first, 0.01),
          reason: 'all four choice buttons must be equal width, got $widths');
    }
  });

  testWidgets('debug answers are flipped 180° as a single block',
      (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: _inTree(
              (context) => questionPromptView(context, _angleQuestion())),
        ),
      ),
    ));

    final answerText = find.text('ANSWER: 2-3-1-4');
    expect(answerText, findsOneWidget);
    for (final expected in ['1: 40°', '2: 25°', '3: 33°', '4: 52°']) {
      expect(find.text(expected), findsOneWidget);
    }

    final transform = tester.widget<Transform>(
      find.ancestor(of: answerText, matching: find.byType(Transform)).first,
    );
    expect(transform.transform.entry(0, 0), closeTo(-1.0, 1e-6));
    expect(transform.transform.entry(1, 1), closeTo(-1.0, 1e-6));
    // All lines share the same single rotated Column parent.
    expect(
      find.descendant(of: find.byWidget(transform), matching: find.text('1: 40°')),
      findsOneWidget,
    );
  });

  testWidgets('review screen displays angle ranking instruction',
      (WidgetTester tester) async {
    final q = _angleQuestion();
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(reviewControllerProvider.notifier).start([q]);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: ReviewScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rank the four angles from smallest to largest.'),
        findsOneWidget);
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
          questionGeneratorProvider.overrideWithValue(_FixedGenerator([q1])),
        ],
        child: const DatStudyApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rotated Cubes'), findsOneWidget);
    expect(find.text('Angles'), findsOneWidget);
    await tester.tap(find.text('Angles'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start Practice'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();

    expect(find.text('Rank the four angles from smallest to largest.'),
        findsOneWidget);
    expect(find.byType(AnswerChoiceButton), findsNWidgets(4));
    for (final choice in (q1.payload as AngleRankingPayload).choices) {
      expect(find.text(choice), findsOneWidget);
    }

    final firstChoice = find.byType(AnswerChoiceButton).first;
    await tester.ensureVisible(firstChoice);
    await tester.pumpAndSettle();
    await tester.tap(firstChoice);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Session Summary'), findsOneWidget);
  });
}
