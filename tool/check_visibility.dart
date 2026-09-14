// Standalone diagnostic: verifies that no cube of any rendered figure is
// completely occluded, so every question image is unambiguous.
//
// Run from the project root:
//   dart run tool/check_visibility.dart [path-to-seed.json]
//
// Defaults to assets/questions/visual_match_v1.json. Exits non-zero if any
// prompt or choice hides a cube under its display rotation (the same analysis
// `hiddenCubes` in models/geometry.dart applies, mirroring CubeFigureView).
import 'dart:convert';
import 'dart:io';

import 'package:dat_study_app/models/geometry.dart';
import 'package:dat_study_app/models/question.dart';

void main(List<String> args) {
  final path = args.isEmpty ? 'assets/questions/visual_match_v1.json' : args.first;
  final questions = _load(path);
  var failures = 0;

  for (final q in questions) {
    final payload = q.payload as VisualMatchPayload;

    final promptHidden = hiddenCubes(payload.baseCubes, payload.promptRotation);
    if (promptHidden.isNotEmpty) {
      failures++;
      stdout.writeln(
          '${q.id}: prompt hides ${promptHidden.length} cube(s): '
          '${promptHidden.map((c) => c.toString()).join(' ')}');
    }

    for (final choice in payload.choices) {
      final hidden = hiddenCubes(choice.cubes, choice.rotation);
      if (hidden.isNotEmpty) {
        failures++;
        stdout.writeln(
            '${q.id}: choice ${choice.id} hides ${hidden.length} cube(s): '
            '${hidden.map((c) => c.toString()).join(' ')}');
      }
    }
  }

  if (failures == 0) {
    stdout.writeln(
        'OK: all ${questions.length} questions show every cube of every figure.');
  } else {
    stderr.writeln('FAIL: $failures figure(s) with fully hidden cubes.');
    exitCode = 1;
  }
}

List<Question> _load(String path) {
  final raw = File(path).readAsStringSync();
  final decoded = jsonDecode(raw) as List<dynamic>;
  return decoded
      .map((e) => Question.fromJson(e as Map<String, dynamic>))
      .toList();
}
