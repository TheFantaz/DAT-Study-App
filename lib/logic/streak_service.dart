import 'dart:math';

import 'date_utils.dart';

/// Streak metadata persisted in the `box_meta` Hive box.
class StreakMeta {
  final int currentStreak;
  final int longestStreak;
  final String lastActiveDate; // 'yyyy-MM-dd', or '' if never active

  const StreakMeta({
    required this.currentStreak,
    required this.longestStreak,
    required this.lastActiveDate,
  });

  factory StreakMeta.empty() =>
      const StreakMeta(currentStreak: 0, longestStreak: 0, lastActiveDate: '');

  factory StreakMeta.fromJson(Map<String, dynamic> json) => StreakMeta(
        currentStreak: (json['current_streak'] as num?)?.toInt() ?? 0,
        longestStreak: (json['longest_streak'] as num?)?.toInt() ?? 0,
        lastActiveDate: json['last_active_date'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'current_streak': currentStreak,
        'longest_streak': longestStreak,
        'last_active_date': lastActiveDate,
      };
}

class StreakService {
  /// Records an active day, returning the updated meta. Completing a session
  /// on a day already logged is a no-op; yesterday continues the streak;
  /// anything else resets to 1.
  static StreakMeta recordActivity(StreakMeta meta, DateTime now) {
    final today = dateKey(now);
    final yesterday = dateKey(now.subtract(const Duration(days: 1)));

    int current;
    if (meta.lastActiveDate == today) {
      current = meta.currentStreak;
    } else if (meta.lastActiveDate == yesterday) {
      current = meta.currentStreak + 1;
    } else {
      current = 1;
    }
    return StreakMeta(
      currentStreak: current,
      longestStreak: max(meta.longestStreak, current),
      lastActiveDate: today,
    );
  }

  /// Streak to display on app open, before any activity today. A gap of more
  /// than one day shows 0 (it becomes 1 once the user completes something).
  static int currentStreakForDisplay(StreakMeta meta, DateTime now) {
    final today = dateKey(now);
    final yesterday = dateKey(now.subtract(const Duration(days: 1)));
    if (meta.lastActiveDate == today || meta.lastActiveDate == yesterday) {
      return meta.currentStreak;
    }
    return 0;
  }
}
