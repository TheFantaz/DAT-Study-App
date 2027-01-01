import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:dat_study_app/logic/progress_providers.dart';
import 'package:dat_study_app/logic/session_controller.dart';
import 'package:dat_study_app/ui/home/home_screen.dart';
import 'package:dat_study_app/ui/session_setup/session_setup_screen.dart';

Widget _buildTestApp({
  required void Function(SessionConfig config) onStart,
}) {
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const HomeScreen(),
      ),
      GoRoute(
        path: '/quiz',
        builder: (_, state) {
          onStart(state.extra as SessionConfig);
          return const Scaffold(body: Text('Quiz Route'));
        },
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      currentStreakProvider.overrideWithValue(0),
      lifetimeStatsProvider.overrideWithValue((0, 0)),
      dueQuestionsProvider.overrideWith((ref) async => const []),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  testWidgets(
      'Start Practice opens duration popup with selected category and 5 min default',
      (WidgetTester tester) async {
    await tester.pumpWidget(_buildTestApp(onStart: (_) {}));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start Practice'));
    await tester.pumpAndSettle();

    expect(find.byType(DurationSetupDialog), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(DurationSetupDialog),
        matching: find.text('Rotated Cubes'),
      ),
      findsOneWidget,
    );

    for (final label in ['1:30', '3 min', '5 min', '10 min', '15 min', '20 min']) {
      expect(find.widgetWithText(ChoiceChip, label), findsOneWidget);
    }

    final defaultChip =
        tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '5 min'));
    expect(defaultChip.selected, isTrue);
  });

  testWidgets('tapping outside the popup dismisses it and stays on Home',
      (WidgetTester tester) async {
    SessionConfig? captured;
    await tester.pumpWidget(_buildTestApp(onStart: (c) => captured = c));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start Practice'));
    await tester.pumpAndSettle();
    expect(find.byType(DurationSetupDialog), findsOneWidget);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(find.byType(DurationSetupDialog), findsNothing);
    expect(find.text('Start Practice'), findsOneWidget);
    expect(find.text('Quiz Route'), findsNothing);
    expect(captured, isNull);
  });

  testWidgets('tapping Cancel dismisses the popup and stays on Home',
      (WidgetTester tester) async {
    SessionConfig? captured;
    await tester.pumpWidget(_buildTestApp(onStart: (c) => captured = c));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start Practice'));
    await tester.pumpAndSettle();
    expect(find.byType(DurationSetupDialog), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.byType(DurationSetupDialog), findsNothing);
    expect(find.text('Start Practice'), findsOneWidget);
    expect(find.text('Quiz Route'), findsNothing);
    expect(captured, isNull);
  });

  testWidgets('selecting 1:30 and tapping Start passes 90 seconds',
      (WidgetTester tester) async {
    SessionConfig? captured;
    await tester.pumpWidget(_buildTestApp(onStart: (c) => captured = c));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start Practice'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '1:30'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();

    expect(find.byType(DurationSetupDialog), findsNothing);
    expect(find.text('Quiz Route'), findsOneWidget);
    expect(captured, isNotNull);
    expect(captured!.seconds, 90);
    expect(captured!.type, 'visual_match');
  });

  testWidgets('selecting Angles then 3 min passes angle_ranking and 180 seconds',
      (WidgetTester tester) async {
    SessionConfig? captured;
    await tester.pumpWidget(_buildTestApp(onStart: (c) => captured = c));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Angles'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start Practice'));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(DurationSetupDialog),
        matching: find.text('Angles'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.widgetWithText(ChoiceChip, '3 min'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();

    expect(find.text('Quiz Route'), findsOneWidget);
    expect(captured, isNotNull);
    expect(captured!.seconds, 180);
    expect(captured!.type, 'angle_ranking');
  });
}
