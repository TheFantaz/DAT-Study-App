import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dat_study_app/logic/generators/session_question_generator.dart';
import 'package:dat_study_app/logic/providers.dart';
import 'package:dat_study_app/logic/review_controller.dart';
import 'package:dat_study_app/main.dart';
import 'package:dat_study_app/models/question.dart';
import 'package:dat_study_app/ui/review/review_screen.dart';
import 'package:dat_study_app/ui/widgets/answer_choice_button.dart';
import 'package:dat_study_app/ui/widgets/cube_counting_view.dart';
import 'package:dat_study_app/ui/widgets/question_views.dart';

import 'test_helpers.dart';

const List<List<int>> _sampleHeights = [
  [3, 2, 1],
  [2, 1, 1],
  [1, 1, 0],
];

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

Question _cubeCountingQuestion({
  String id = 'cc-test-p1',
  List<List<int>> heights = _sampleHeights,
  int targetSides = 3,
  int partIndex = 1,
  int partCount = 3,
  int figureIndex = 1,
  List<int>? choices,
  String explanation = 'Count the exposed faces for each cube.',
}) {
  final counts = countPaintedSides(heights);
  final correctCount = counts[targetSides]!;
  final resolvedChoices = choices != null
      ? (List<int>.of(choices)..sort())
      : (<int>[
          if (correctCount >= 2) correctCount - 2 else correctCount + 4,
          if (correctCount >= 1) correctCount - 1 else correctCount + 3,
          correctCount,
          correctCount + 1,
          correctCount + 2,
        ]..sort());
  final totalCubes = heights.fold<int>(
    0,
    (sum, col) => sum + col.fold<int>(0, (s, h) => s + h),
  );
  return Question(
    id: id,
    type: 'cube_counting',
    difficulty: 2,
    tags: const ['cube_counting', 'pat'],
    explanation: explanation,
    payload: CubeCountingPayload(
      heights: heights,
      targetSides: targetSides,
      choices: resolvedChoices,
      correctIndex: resolvedChoices.indexOf(correctCount),
      figureIndex: figureIndex,
      partIndex: partIndex,
      partCount: partCount,
      totalCubes: totalCubes,
      countsBySides: counts,
    ),
  );
}

void main() {
  setUpAll(initTestHive);

  testWidgets(
      'CubeCountingFigureView renders empty, regular, and highlighted stacks in light and dark themes',
      (WidgetTester tester) async {
    final highlighted = cubesWithPaintedSides(_sampleHeights, 3);
    expect(highlighted, isNotEmpty);

    for (final brightness in [Brightness.light, Brightness.dark]) {
      final theme = ThemeData(brightness: brightness);

      // Empty heights
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: const Scaffold(
          body: Center(child: CubeCountingFigureView(heights: [])),
        ),
      ));
      expect(tester.takeException(), isNull);
      expect(find.byType(CubeCountingFigureView), findsOneWidget);

      // Regular stack
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: const Scaffold(
          body: Center(child: CubeCountingFigureView(heights: _sampleHeights)),
        ),
      ));
      expect(tester.takeException(), isNull);

      // Highlighted stack
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Center(
            child: CubeCountingFigureView(
              heights: _sampleHeights,
              highlightedCubes: highlighted,
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final customPaint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(CubeCountingFigureView),
          matching: find.byType(CustomPaint),
        ),
      );
      final painter = customPaint.painter! as CubeCountingPainter;
      expect(painter.highlightedCubes, equals(highlighted));
      expect(painter.brightness, brightness);
    }
  });

  testWidgets(
      'QuestionAnswerGrid renders 5 choices A-E on 360x800 without overflow and taps correct index',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final q = _cubeCountingQuestion(targetSides: 3);
    final payload = q.payload as CubeCountingPayload;
    int? tappedIndex;

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: QuestionAnswerGrid(
            question: q,
            enabled: true,
            stateFor: (_) => ChoiceVisualState.normal,
            onAnswer: (i) => tappedIndex = i,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(AnswerChoiceButton), findsNWidgets(5));

    for (var i = 0; i < 5; i++) {
      expect(find.text(String.fromCharCode(65 + i)), findsOneWidget);
      expect(find.text('${payload.choices[i]}'), findsOneWidget);
    }

    await tester.tap(find.byType(AnswerChoiceButton).at(payload.correctIndex));
    expect(tappedIndex, payload.correctIndex);
  });

  testWidgets(
      'full quiz flow: Cube Counting navigates Figure 1 Part 1 to Part 2',
      (WidgetTester tester) async {
    final p1 = _cubeCountingQuestion(
      id: 'cc-1-p1',
      targetSides: 3,
      partIndex: 1,
      partCount: 3,
    );
    final p2 = _cubeCountingQuestion(
      id: 'cc-1-p2',
      targetSides: 4,
      partIndex: 2,
      partCount: 3,
    );
    final p3 = _cubeCountingQuestion(
      id: 'cc-1-p3',
      targetSides: 2,
      partIndex: 3,
      partCount: 3,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          questionGeneratorProvider
              .overrideWithValue(_FixedGenerator([p1, p2, p3])),
        ],
        child: const DatStudyApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rotated Cubes'), findsOneWidget);
    expect(find.text('Cube Counting'), findsOneWidget);
    await tester.tap(find.text('Cube Counting'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start Practice'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Figure 1 · Part 1 of 3'), findsOneWidget);
    expect(find.textContaining('3 painted sides?'), findsOneWidget);
    expect(find.byType(CubeCountingFigureView), findsOneWidget);
    expect(find.byType(AnswerChoiceButton), findsNWidgets(5));

    final choice = find.byType(AnswerChoiceButton).at(p1.correctAnswerIndex);
    await tester.ensureVisible(choice);
    await tester.pumpAndSettle();
    await tester.tap(choice);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.textContaining('Figure 1 · Part 2 of 3'), findsOneWidget);
    expect(find.textContaining('4 painted sides?'), findsOneWidget);
  });

  testWidgets(
      'ReviewScreen reveals explanation and passes highlightedCubes on answer',
      (WidgetTester tester) async {
    final q = _cubeCountingQuestion(
      targetSides: 3,
      explanation: 'Exactly the highlighted cubes have 3 painted sides.',
    );
    final payload = q.payload as CubeCountingPayload;
    final expectedHighlights = payload.cubesWithSides(payload.targetSides);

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

    expect(find.textContaining('Figure 1 · Part 1 of 3'), findsOneWidget);
    expect(find.text('Explanation'), findsNothing);

    CubeCountingFigureView figureView() =>
        tester.widget<CubeCountingFigureView>(
            find.byType(CubeCountingFigureView));

    expect(figureView().highlightedCubes, isNull);

    final correctButton =
        find.byType(AnswerChoiceButton).at(payload.correctIndex);
    await tester.ensureVisible(correctButton);
    await tester.pumpAndSettle();
    await tester.tap(correctButton);
    await tester.pumpAndSettle();

    expect(container.read(reviewControllerProvider).isRevealed, isTrue);
    expect(find.text('Explanation'), findsOneWidget);
    expect(
      find.text('Exactly the highlighted cubes have 3 painted sides.'),
      findsOneWidget,
    );
    expect(figureView().highlightedCubes, equals(expectedHighlights));
  });
}
