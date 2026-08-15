import 'dart:io';

import 'package:hive/hive.dart';

import 'package:dat_study_app/data/progress_repository.dart';

/// Initializes Hive against a throwaway temp directory (so it doesn't touch
/// the real app data or require path_provider's platform channel) and opens
/// the app's boxes. Call once per test file in setUpAll.
Future<void> initTestHive() async {
  final dir = Directory.systemTemp.createTempSync('dat_hive_test');
  Hive.init(dir.path);
  await ProgressRepository.openBoxes();
}
