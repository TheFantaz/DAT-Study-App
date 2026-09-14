import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/question.dart';

/// Loads bundled JSON question files and exposes them as typed [Question]
/// objects, keyed by question `type`.
///
/// Content is decoupled from code: adding a new content pack only requires
/// dropping a JSON file into `assets/questions/` and adding its path to
/// [_contentFiles] below.
class QuestionRepository {
  static const List<String> _contentFiles = [
    'assets/questions/visual_match_v1.json',
    'assets/questions/angle_ranking_v1.json',
    // 'assets/questions/math_v1.json', // Phase 6
  ];

  final AssetBundle _bundle;

  QuestionRepository({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  /// All questions across every registered content file.
  Future<List<Question>> loadAll() async {
    final questions = <Question>[];
    for (final path in _contentFiles) {
      questions.addAll(await loadFile(path));
    }
    return questions;
  }

  /// The pool of questions of a given [type] (e.g. 'visual_match').
  Future<List<Question>> poolFor(String type) async =>
      (await loadAll()).where((q) => q.type == type).toList();

  /// Loads a single content file, skipping malformed entries rather than
  /// crashing, so a bad imported question set fails gracefully.
  Future<List<Question>> loadFile(String path) async {
    try {
      final raw = await _bundle.loadString(path);
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        throw const FormatException('expected a top-level JSON array');
      }

      final questions = <Question>[];
      for (final item in decoded) {
        try {
          questions.add(Question.fromJson(item as Map<String, dynamic>));
        } catch (e) {
          debugPrint('Skipping malformed question in $path: $e');
        }
      }
      return questions;
    } catch (e) {
      debugPrint('Failed to load $path: $e');
      return const [];
    }
  }
}
