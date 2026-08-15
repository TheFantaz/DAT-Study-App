import 'package:flutter_test/flutter_test.dart';

import 'package:dat_study_app/logic/streak_service.dart';

void main() {
  test('first activity sets streak to 1', () {
    final updated =
        StreakService.recordActivity(StreakMeta.empty(), DateTime(2026, 8, 13));
    expect(updated.currentStreak, 1);
    expect(updated.longestStreak, 1);
    expect(updated.lastActiveDate, '2026-08-13');
  });

  test('same-day activity does not change the streak', () {
    final meta = StreakMeta(
        currentStreak: 3, longestStreak: 5, lastActiveDate: '2026-08-13');
    final updated =
        StreakService.recordActivity(meta, DateTime(2026, 8, 13, 20, 0));
    expect(updated.currentStreak, 3);
    expect(updated.longestStreak, 5);
  });

  test('yesterday continues the streak', () {
    final meta = StreakMeta(
        currentStreak: 3, longestStreak: 3, lastActiveDate: '2026-08-12');
    final updated = StreakService.recordActivity(meta, DateTime(2026, 8, 13));
    expect(updated.currentStreak, 4);
    expect(updated.longestStreak, 4);
  });

  test('gap day resets streak to 1 but keeps longest', () {
    final meta = StreakMeta(
        currentStreak: 7, longestStreak: 9, lastActiveDate: '2026-08-10');
    final updated = StreakService.recordActivity(meta, DateTime(2026, 8, 13));
    expect(updated.currentStreak, 1);
    expect(updated.longestStreak, 9);
  });

  test('display: gap shows 0 before activity today', () {
    final meta = StreakMeta(
        currentStreak: 7, longestStreak: 9, lastActiveDate: '2026-08-10');
    expect(StreakService.currentStreakForDisplay(meta, DateTime(2026, 8, 13)), 0);
  });

  test('display: yesterday keeps streak alive', () {
    final meta = StreakMeta(
        currentStreak: 7, longestStreak: 9, lastActiveDate: '2026-08-12');
    expect(StreakService.currentStreakForDisplay(meta, DateTime(2026, 8, 13)), 7);
  });

  test('display: already active today shows current streak', () {
    final meta = StreakMeta(
        currentStreak: 7, longestStreak: 9, lastActiveDate: '2026-08-13');
    expect(StreakService.currentStreakForDisplay(meta, DateTime(2026, 8, 13)), 7);
  });
}
