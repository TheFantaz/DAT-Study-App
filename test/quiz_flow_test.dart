import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dat_study_app/logic/generators/session_question_generator.dart';
import 'package:dat_study_app/logic/providers.dart';
import 'package:dat_study_app/logic/session_controller.dart';
import 'package:dat_study_app/main.dart';
import 'package:dat_study_app/models/geometry.dart';
import 'package:dat_study_app/models/question.dart';
import 'package:dat_study_app/ui/widgets/answer_choice_button.dart';

import 'test_helpers.dart';

Question _visualMatchQuestion(String id) {
  const base = [
    Cube(0, 0, 0),
    Cube(1, 0, 0),
    Cube(1, 1, 0),
    Cube(1, 1, 1),
  ];
  return Question(
    id: id,
    type: 'visual_match',
    difficulty: 2,
    tags: const ['rotation', 'cubes'],
    explanation: 'test explanation',
    payload: const VisualMatchPayload(
      baseCubes: base,
      promptRotation: Rotation(x: 20, y: -30, z: 0),
      choices: [
        VisualChoice(
            id: 'A',
            cubes: base,
            rotation: Rotation(x: 20, y: 60, z: 0),
            isCorrect: true,
            algorithm: ChoiceAlgorithm.rotation),
        VisualChoice(
            id: 'B',
            cubes: [Cube(-1, 0, 0), Cube(-1, 1, 0), Cube(-1, 1, 1), Cube(0, 0, 0)],
            rotation: Rotation(x: 20, y: 60, z: 0),
            isCorrect: false,
            algorithm: ChoiceAlgorithm.mirror),
        VisualChoice(
            id: 'C',
            cubes: [Cube(0, 0, 0), Cube(1, 0, 0), Cube(1, 1, 0)],
            rotation: Rotation(x: 20, y: 60, z: 0),
            isCorrect: false,
            algorithm: ChoiceAlgorithm.subtraction),
        VisualChoice(
            id: 'D',
            cubes: [Cube(0, 0, 0), Cube(1, 0, 0), Cube(2, 0, 0), Cube(2, 1, 0)],
            rotation: Rotation(x: 20, y: 60, z: 0),
            isCorrect: false,
            algorithm: ChoiceAlgorithm.shift),
      ],
    ),
  );
}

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

void main() {
  setUpAll(() async {
    await initTestHive();
  });

  testWidgets('timed session: answer flash, auto-advance, and completion',
      (WidgetTester tester) async {
    final q1 = _visualMatchQuestion('q1');
    final q2 = _visualMatchQuestion('q2');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          questionGeneratorProvider.overrideWithValue(_FixedGenerator([q1, q2])),
        ],
        child: const DatStudyApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Home -> setup -> start.
    await tester.tap(find.text('Start Practice'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(DatStudyApp)),
      listen: false,
    );
    var session = container.read(sessionControllerProvider);
    expect(session.status, SessionStatus.running);
    expect(session.queue.length, 2);
    expect(session.currentQuestion?.id, isNotNull);

    // Debug builds show which algorithm produced each choice box.
    for (final label in ['rotate', 'flip', 'remove', 'shift']) {
      expect(find.text(label), findsOneWidget,
          reason: 'expected a "$label" algorithm badge on the quiz grid');
    }

    // Answer the first question (choice A, the correct one).
    final firstChoice = find.byType(AnswerChoiceButton).first;
    await tester.ensureVisible(firstChoice);
    await tester.pumpAndSettle();
    await tester.tap(firstChoice);
    await tester.pump(const Duration(milliseconds: 100));

    session = container.read(sessionControllerProvider);
    expect(session.selectedIndex, 0);
    expect(session.lastAnswerCorrect, isTrue);
    expect(session.currentIndex, 0); // not advanced yet during flash

    // Flash expires -> auto-advance to the second question.
    await tester.pump(const Duration(milliseconds: 400));
    session = container.read(sessionControllerProvider);
    expect(session.currentIndex, 1);
    expect(session.selectedIndex, isNull);

    // Answer the second (and last) question, then it auto-finishes.
    final secondChoice = find.byType(AnswerChoiceButton).first;
    await tester.ensureVisible(secondChoice);
    await tester.pumpAndSettle();
    await tester.tap(secondChoice);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    session = container.read(sessionControllerProvider);
    expect(session.status, SessionStatus.finished);
    expect(session.totalAnswered, 2);
    expect(session.correctCount, 2);

    // Progress was persisted and we landed on the summary screen.
    expect(find.text('Session Summary'), findsOneWidget);
  });
}
