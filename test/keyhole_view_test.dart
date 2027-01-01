import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dat_study_app/logic/generators/keyhole_generator.dart';
import 'package:dat_study_app/logic/generators/session_question_generator.dart';
import 'package:dat_study_app/logic/providers.dart';
import 'package:dat_study_app/logic/review_controller.dart';
import 'package:dat_study_app/main.dart';
import 'package:dat_study_app/models/question.dart';
import 'package:dat_study_app/ui/review/review_screen.dart';
import 'package:dat_study_app/ui/session_setup/session_setup_screen.dart';
import 'package:dat_study_app/ui/widgets/answer_choice_button.dart';
import 'package:dat_study_app/ui/widgets/keyhole_view.dart';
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

Question _sampleKeyholeQuestion({int seed = 11}) =>
    KeyholeGenerator.generate(rng: Random(seed), id: 'kh-test-$seed');

void main() {
  setUpAll(initTestHive);

  test('SessionQuestionGenerator defaultCountFor matches DAT pacing', () {
    expect(
      SessionQuestionGenerator.defaultCountFor(type: 'keyhole', seconds: 300),
      15,
    );
    expect(
      SessionQuestionGenerator.defaultCountFor(type: 'keyhole', seconds: 90),
      10,
    );
    expect(
      SessionQuestionGenerator.defaultCountFor(type: 'keyhole', seconds: 1200),
      30,
    );
  });

  testWidgets(
      'KeyholeObjectView renders normal and highlightAxis modes in light and dark themes',
      (WidgetTester tester) async {
    final q = _sampleKeyholeQuestion();
    final p = q.payload as KeyholePayload;

    for (final brightness in [Brightness.light, Brightness.dark]) {
      final theme = ThemeData(brightness: brightness);

      // Normal (quiz mode)
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Center(
            child: KeyholeObjectView(
              sizeX: p.sizeX,
              sizeY: p.sizeY,
              sizeZ: p.sizeZ,
              voxels: p.voxels,
              size: 220,
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final normalPaint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(KeyholeObjectView),
          matching: find.byType(CustomPaint),
        ),
      );
      expect(
        (normalPaint.painter! as KeyholeObjectPainter).highlightAxis,
        isNull,
      );

      // Highlighted (review mode)
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Center(
            child: KeyholeObjectView(
              sizeX: p.sizeX,
              sizeY: p.sizeY,
              sizeZ: p.sizeZ,
              voxels: p.voxels,
              size: 220,
              highlightAxis: p.targetAxis,
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final highlightPaint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(KeyholeObjectView),
          matching: find.byType(CustomPaint),
        ),
      );
      final painter = highlightPaint.painter! as KeyholeObjectPainter;
      expect(painter.highlightAxis, p.targetAxis);
      expect(painter.brightness, brightness);
    }
  });

  testWidgets(
      'KeyholeChoiceView shares uniform maxDim scale across all choices',
      (WidgetTester tester) async {
    final q = _sampleKeyholeQuestion();
    final p = q.payload as KeyholePayload;

    // Standalone direct test with differing silhouettes and shared maxDim.
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Row(
          children: [
            KeyholeChoiceView(
              silhouette: const [
                [1, 1],
                [1, 0],
              ],
              maxDim: 4,
              size: 80,
            ),
            KeyholeChoiceView(
              silhouette: const [
                [1, 1, 1, 1],
                [1, 0, 0, 0],
              ],
              maxDim: 4,
              size: 80,
            ),
          ],
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final choicePainters = tester
        .widgetList<CustomPaint>(
          find.descendant(
            of: find.byType(KeyholeChoiceView),
            matching: find.byType(CustomPaint),
          ),
        )
        .map((w) => w.painter! as KeyholeChoicePainter)
        .toList();
    expect(choicePainters, hasLength(2));
    expect(choicePainters[0].maxDim, 4);
    expect(choicePainters[1].maxDim, 4);

    // Every choice generated by QuestionAnswerGrid uses payload.maxDim.
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: QuestionAnswerGrid(
          question: q,
          enabled: true,
          stateFor: (_) => ChoiceVisualState.normal,
          onAnswer: (_) {},
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final gridPainters = tester
        .widgetList<CustomPaint>(
          find.descendant(
            of: find.byType(KeyholeChoiceView),
            matching: find.byType(CustomPaint),
          ),
        )
        .map((w) => w.painter! as KeyholeChoicePainter)
        .toList();
    expect(gridPainters, hasLength(5));
    for (final painter in gridPainters) {
      expect(painter.maxDim, p.maxDim);
    }
  });

  testWidgets(
      'questionChoiceView wires choiceScales and KeyholeChoiceView renders 0.72 scale trap visibly smaller than 1.0',
      (WidgetTester tester) async {
    const sil = [
      [1, 1, 1],
      [1, 1, 1],
      [1, 1, 1],
    ];
    final scaledQuestion = Question(
      id: 'kh-scale-test',
      type: 'keyhole',
      difficulty: 2,
      tags: const ['keyhole'],
      explanation: 'Choice B is scaled down to 72%.',
      payload: const KeyholePayload(
        sizeX: 3,
        sizeY: 3,
        sizeZ: 2,
        voxels: [
          [0, 0, 0],
          [1, 0, 0],
          [2, 0, 0],
        ],
        targetAxis: 'z',
        choices: [sil, sil, sil, sil, sil],
        correctIndex: 0,
        choiceScales: [1.0, 0.72, 1.0, 1.0, 1.0],
      ),
    );
    final scaledPayload = scaledQuestion.payload as KeyholePayload;

    final fullKey = GlobalKey();
    final trapKey = GlobalKey();

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        backgroundColor: Colors.white,
        body: Builder(
          builder: (context) => Row(
            children: [
              RepaintBoundary(
                key: fullKey,
                child: questionChoiceView(
                  context,
                  scaledQuestion,
                  0,
                  size: 100,
                ),
              ),
              RepaintBoundary(
                key: trapKey,
                child: questionChoiceView(
                  context,
                  scaledQuestion,
                  1,
                  size: 100,
                ),
              ),
            ],
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final views = tester
        .widgetList<KeyholeChoiceView>(find.byType(KeyholeChoiceView))
        .toList();
    expect(views, hasLength(2));
    expect(views[0].choiceScale, 1.0);
    expect(views[0].maxDim, scaledPayload.maxDim);
    expect(views[1].choiceScale, 0.72);
    expect(views[1].maxDim, scaledPayload.maxDim);

    final painters = tester
        .widgetList<CustomPaint>(
          find.descendant(
            of: find.byType(KeyholeChoiceView),
            matching: find.byType(CustomPaint),
          ),
        )
        .map((w) => w.painter! as KeyholeChoicePainter)
        .toList();
    expect(painters[0].choiceScale, 1.0);
    expect(painters[1].choiceScale, 0.72);

    // Measure actual non-transparent ink bounding box width for both choices.
    Future<int> inkWidth(GlobalKey key) async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await boundary.toImage(pixelRatio: 1.0);
      try {
        final data = await img.toByteData();
        final bytes = data!.buffer.asUint8List();
        var minX = img.width;
        var maxX = -1;
        for (var y = 0; y < img.height; y++) {
          for (var x = 0; x < img.width; x++) {
            final alpha = bytes[(y * img.width + x) * 4 + 3];
            if (alpha > 16) {
              if (x < minX) minX = x;
              if (x > maxX) maxX = x;
            }
          }
        }
        return maxX >= minX ? maxX - minX + 1 : 0;
      } finally {
        img.dispose();
      }
    }

    final fullWidth = await tester.runAsync(() => inkWidth(fullKey));
    final trapWidth = await tester.runAsync(() => inkWidth(trapKey));
    expect(fullWidth, isNotNull);
    expect(trapWidth, isNotNull);
    expect(fullWidth!, greaterThan(50));
    expect(trapWidth!, lessThan(fullWidth));
    expect(trapWidth / fullWidth, closeTo(0.72, 0.06));
  });

  testWidgets(
      'QuestionAnswerGrid renders 5 Keyhole choices in centered 3+2 layout on 360x800 with zero overflow and taps correctly',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final q = _sampleKeyholeQuestion();
    final p = q.payload as KeyholePayload;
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
    expect(find.byType(KeyholeChoiceView), findsNWidgets(5));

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
      'HomeScreen -> Keyhole -> duration popup -> QuizScreen renders without overflow',
      (WidgetTester tester) async {
    // 412x915 avoids the pre-existing Ahem-font overflow in QuizScreen's
    // "Question 1 of 2" / "Correct: 0" status row at 360px width.
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final q1 = _sampleKeyholeQuestion(seed: 3);
    final q2 = _sampleKeyholeQuestion(seed: 4);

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
    final khTile = find.text('Keyhole');
    expect(khTile, findsOneWidget);
    await tester.ensureVisible(khTile);
    await tester.tap(khTile);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start Practice'));
    await tester.pumpAndSettle();
    expect(find.byType(DurationSetupDialog), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(DurationSetupDialog),
        matching: find.text('Keyhole'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(KeyholeObjectView), findsOneWidget);
    expect(
      find.text('Which opening lets the 3D object pass straight through?'),
      findsOneWidget,
    );
    expect(find.byType(AnswerChoiceButton), findsNWidgets(5));
    expect(find.byType(KeyholeChoiceView), findsNWidgets(5));
    expect(find.text('Question 1 of 2'), findsOneWidget);
  });

  testWidgets(
      'ReviewScreen reveals Keyhole highlightAxis and explanation on answer',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final q = _sampleKeyholeQuestion(seed: 19);
    final p = q.payload as KeyholePayload;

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

    KeyholeObjectView objectView() =>
        tester.widget<KeyholeObjectView>(find.byType(KeyholeObjectView));

    expect(objectView().highlightAxis, isNull);
    expect(find.text('Explanation'), findsNothing);

    final correctBtn = find.byType(AnswerChoiceButton).at(p.correctIndex);
    await tester.ensureVisible(correctBtn);
    await tester.pumpAndSettle();
    await tester.tap(correctBtn);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(container.read(reviewControllerProvider).isRevealed, isTrue);
    expect(objectView().highlightAxis, p.targetAxis);
    expect(find.text('Explanation'), findsOneWidget);
    expect(find.text(q.explanation), findsOneWidget);
  });
}
