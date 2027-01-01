import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dat_study_app/logic/generators/hole_punching_generator.dart';
import 'package:dat_study_app/logic/generators/session_question_generator.dart';
import 'package:dat_study_app/logic/providers.dart';
import 'package:dat_study_app/logic/review_controller.dart';
import 'package:dat_study_app/main.dart';
import 'package:dat_study_app/models/question.dart';
import 'package:dat_study_app/ui/review/review_screen.dart';
import 'package:dat_study_app/ui/session_setup/session_setup_screen.dart';
import 'package:dat_study_app/ui/widgets/answer_choice_button.dart';
import 'package:dat_study_app/ui/widgets/hole_punching_view.dart';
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

Question _sampleHolePunchingQuestion({int seed = 42}) =>
    HolePunchingGenerator.generate(rng: Random(seed), id: 'hp-test-$seed');

void main() {
  setUpAll(initTestHive);

  test('SessionQuestionGenerator defaultCountFor matches DAT pacing', () {
    expect(
      SessionQuestionGenerator.defaultCountFor(
        type: 'hole_punching',
        seconds: 300,
      ),
      15,
    );
    expect(
      SessionQuestionGenerator.defaultCountFor(
        type: 'hole_punching',
        seconds: 90,
      ),
      10,
    );
    expect(
      SessionQuestionGenerator.defaultCountFor(
        type: 'hole_punching',
        seconds: 1200,
      ),
      30,
    );
  });

  testWidgets(
      'HolePunchingPromptView renders quiz and review highlight modes in light and dark themes',
      (WidgetTester tester) async {
    final q = _sampleHolePunchingQuestion();
    final p = q.payload as HolePunchingPayload;
    final answerHoles = p.choices[p.correctIndex];

    for (final brightness in [Brightness.light, Brightness.dark]) {
      final theme = ThemeData(brightness: brightness);

      // Quiz mode (blind)
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Center(
            child: HolePunchingPromptView(
              folds: p.folds,
              punches: p.punches,
              size: 300,
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(HolePunchingPromptView), findsOneWidget);
      expect(find.text('Unfolded Result'), findsNothing);

      // Review mode (highlighted answer)
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Center(
            child: HolePunchingPromptView(
              folds: p.folds,
              punches: p.punches,
              size: 300,
              highlightAnswer: true,
              answerHoles: answerHoles,
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Unfolded Result'), findsOneWidget);

      final prompt = tester.widget<HolePunchingPromptView>(
        find.byType(HolePunchingPromptView),
      );
      expect(prompt.highlightAnswer, isTrue);
      expect(prompt.answerHoles, equals(answerHoles));
    }
  });

  testWidgets(
      'HolePunchingChoiceView renders empty and populated hole grids in light and dark themes',
      (WidgetTester tester) async {
    final q = _sampleHolePunchingQuestion();
    final p = q.payload as HolePunchingPayload;

    for (final brightness in [Brightness.light, Brightness.dark]) {
      final theme = ThemeData(brightness: brightness);
      for (final holes in [const <GridCell>[], p.choices[p.correctIndex]]) {
        await tester.pumpWidget(MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Center(
              child: HolePunchingChoiceView(holes: holes, size: 76),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(HolePunchingChoiceView), findsOneWidget);
      }
    }
  });

  testWidgets(
      'QuestionAnswerGrid renders 5 Hole Punching choices in centered 3+2 layout on 360x800 with zero overflow and taps correctly',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final q = _sampleHolePunchingQuestion();
    final p = q.payload as HolePunchingPayload;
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
    expect(find.byType(HolePunchingChoiceView), findsNWidgets(5));

    for (var i = 0; i < 5; i++) {
      expect(find.text(String.fromCharCode(65 + i)), findsOneWidget);
    }

    // Verify 3+2 centered row geometry and uniform tile widths.
    final rects = [
      for (var i = 0; i < 5; i++)
        tester.getRect(find.byType(AnswerChoiceButton).at(i)),
    ];
    for (var i = 1; i < 5; i++) {
      expect(rects[i].width, closeTo(rects[0].width, 0.5));
    }
    expect(rects[0].top, closeTo(rects[1].top, 0.5));
    expect(rects[1].top, closeTo(rects[2].top, 0.5));
    expect(rects[3].top, closeTo(rects[4].top, 0.5));
    expect(rects[3].top, greaterThan(rects[0].bottom));
    final bottomCenterX = (rects[3].left + rects[4].right) / 2;
    expect(bottomCenterX, closeTo(180.0, 1.0));

    await tester.tap(find.byType(AnswerChoiceButton).at(p.correctIndex));
    expect(tappedIndex, p.correctIndex);
  });

  testWidgets(
      'HomeScreen -> Hole Punching -> duration popup -> QuizScreen renders without overflow',
      (WidgetTester tester) async {
    // 412x915 avoids the pre-existing Ahem-font overflow in QuizScreen's
    // "Question 1 of 2" / "Correct: 0" status row at 360px width.
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final q1 = _sampleHolePunchingQuestion(seed: 1);
    final q2 = _sampleHolePunchingQuestion(seed: 2);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          questionGeneratorProvider.overrideWithValue(_FixedGenerator([q1, q2])),
        ],
        child: const DatStudyApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rotated Cubes'), findsOneWidget);
    final hpTile = find.text('Hole Punching');
    expect(hpTile, findsOneWidget);
    await tester.ensureVisible(hpTile);
    await tester.tap(hpTile);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start Practice'));
    await tester.pumpAndSettle();
    expect(find.byType(DurationSetupDialog), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(DurationSetupDialog),
        matching: find.text('Hole Punching'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(HolePunchingPromptView), findsOneWidget);
    expect(
      find.text('Which unfolded paper matches the fold and punch sequence?'),
      findsOneWidget,
    );
    expect(find.byType(AnswerChoiceButton), findsNWidgets(5));
    expect(find.byType(HolePunchingChoiceView), findsNWidgets(5));
    expect(find.text('Question 1 of 2'), findsOneWidget);
  });

  testWidgets(
      'ReviewScreen reveals Hole Punching unfolded result and explanation on answer',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final q = _sampleHolePunchingQuestion(seed: 7);
    final p = q.payload as HolePunchingPayload;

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
    expect(tester.takeException(), isNull);

    HolePunchingPromptView promptView() =>
        tester.widget<HolePunchingPromptView>(
          find.byType(HolePunchingPromptView),
        );

    expect(promptView().highlightAnswer, isFalse);
    expect(find.text('Unfolded Result'), findsNothing);
    expect(find.text('Explanation'), findsNothing);

    final correctBtn = find.byType(AnswerChoiceButton).at(p.correctIndex);
    await tester.ensureVisible(correctBtn);
    await tester.pumpAndSettle();
    await tester.tap(correctBtn);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(container.read(reviewControllerProvider).isRevealed, isTrue);
    expect(promptView().highlightAnswer, isTrue);
    expect(promptView().answerHoles, equals(p.choices[p.correctIndex]));
    expect(find.text('Unfolded Result'), findsOneWidget);
    expect(find.text('Explanation'), findsOneWidget);
    expect(find.text(q.explanation), findsOneWidget);
  });
}
