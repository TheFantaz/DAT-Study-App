import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dat_study_app/main.dart';

import 'test_helpers.dart';

void main() {
  setUpAll(() async {
    await initTestHive();
  });

  testWidgets('app boots to home screen', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: DatStudyApp()));
    await tester.pumpAndSettle();

    expect(find.text('DAT Study'), findsOneWidget);
    expect(find.text('Start Practice'), findsOneWidget);
  });
}
