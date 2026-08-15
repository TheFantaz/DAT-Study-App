import 'package:hive/hive.dart';

import '../logic/streak_service.dart';
import '../models/progress_entry.dart';
import '../models/session_result.dart';

/// Hive-backed persistence for streak metadata, per-question progress, and the
/// append-only session history.
class ProgressRepository {
  static const String metaBoxName = 'box_meta';
  static const String progressBoxName = 'box_progress';
  static const String sessionsBoxName = 'box_sessions';
  static const String metaKey = 'meta';

  static Future<void> openBoxes() async {
    if (!Hive.isBoxOpen(metaBoxName)) {
      await Hive.openBox(metaBoxName);
    }
    if (!Hive.isBoxOpen(progressBoxName)) {
      await Hive.openBox(progressBoxName);
    }
    if (!Hive.isBoxOpen(sessionsBoxName)) {
      await Hive.openBox(sessionsBoxName);
    }
  }

  Box get _metaBox => Hive.box(metaBoxName);
  Box get _progressBox => Hive.box(progressBoxName);
  Box get _sessionsBox => Hive.box(sessionsBoxName);

  StreakMeta getMeta() {
    final raw = _metaBox.get(metaKey);
    if (raw is Map) return StreakMeta.fromJson(Map<String, dynamic>.from(raw));
    return StreakMeta.empty();
  }

  void putMeta(StreakMeta meta) => _metaBox.put(metaKey, meta.toJson());

  ProgressEntry? getProgress(String questionId) {
    final raw = _progressBox.get(questionId);
    if (raw is Map) {
      return ProgressEntry.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }

  void putProgress(ProgressEntry entry) =>
      _progressBox.put(entry.questionId, entry.toJson());

  List<ProgressEntry> allProgress() => _progressBox.values
      .map((raw) => ProgressEntry.fromJson(Map<String, dynamic>.from(raw as Map)))
      .toList();

  void addSession(SessionResult result) =>
      _sessionsBox.put(result.id, result.toJson());
}
