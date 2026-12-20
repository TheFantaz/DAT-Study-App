import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:dat_study_app/logic/session_controller.dart';
import 'package:dat_study_app/ui/session_setup/session_setup_screen.dart';

Widget _buildTestApp({
  required void Function(SessionConfig config) onStart,
  String? initialType,
}) {
  final router = GoRouter(
    initialLocation: '/setup',
    routes: [
      GoRoute(
        path: '/setup',
        builder: (_, _) => SessionSetupScreen(initialType: initialType),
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
  return MaterialApp.router(routerConfig: router);
}

void main() {
  testWidgets('renders all six duration chips with 5 min selected by default',
      (WidgetTester tester) async {
    await tester.pumpWidget(_buildTestApp(onStart: (_) {}));
    await tester.pumpAndSettle();

    for (final label in ['1:30', '3 min', '5 min', '10 min', '15 min', '20 min']) {
      expect(find.widgetWithText(ChoiceChip, label), findsOneWidget);
    }

    final defaultChip =
        tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '5 min'));
    expect(defaultChip.selected, isTrue);
  });

  testWidgets('selecting 1:30 and tapping Start passes 90 seconds',
      (WidgetTester tester) async {
    SessionConfig? captured;
    await tester.pumpWidget(_buildTestApp(onStart: (c) => captured = c));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ChoiceChip, '1:30'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();

    expect(captured, isNotNull);
    expect(captured!.seconds, 90);
    expect(captured!.type, 'visual_match');
  });

  testWidgets('selecting 3 min and tapping Start passes 180 seconds',
      (WidgetTester tester) async {
    SessionConfig? captured;
    await tester.pumpWidget(_buildTestApp(onStart: (c) => captured = c));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ChoiceChip, '3 min'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();

    expect(captured, isNotNull);
    expect(captured!.seconds, 180);
    expect(captured!.type, 'visual_match');
  });
}
