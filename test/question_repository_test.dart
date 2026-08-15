import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dat_study_app/data/question_repository.dart';

class _FakeBundle extends AssetBundle {
  final Map<String, String> assets;
  _FakeBundle(this.assets);

  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    final value = assets[key];
    if (value == null) {
      throw Exception('asset not found: $key');
    }
    return value;
  }

  @override
  Future<ByteData> load(String key) async {
    throw UnimplementedError();
  }
}

const _validQuestion = {
  'id': 'vm-0001',
  'type': 'visual_match',
  'difficulty': 2,
  'tags': ['rotation', 'cubes'],
  'explanation': 'e',
  'payload': {
    'base_cubes': [
      [0, 0, 0],
      [1, 0, 0],
      [1, 1, 0],
    ],
    'prompt_rotation': {'x': 20, 'y': -30, 'z': 0},
    'choices': [
      {
        'id': 'A',
        'cubes': [
          [0, 0, 0],
          [1, 0, 0],
          [1, 1, 0],
        ],
        'rotation': {'x': 20, 'y': 60, 'z': 0},
        'is_correct': true,
      },
      {
        'id': 'B',
        'cubes': [
          [0, 0, 0],
          [1, 0, 0],
        ],
        'rotation': {'x': 20, 'y': 60, 'z': 0},
        'is_correct': false,
      },
    ],
  },
};

void main() {
  test('skips malformed entries and keeps valid ones', () async {
    final list = [
      _validQuestion,
      {'id': 'broken'}, // missing type/payload
      'not-a-map',
    ];
    final repo = QuestionRepository(
      bundle: _FakeBundle({'assets/questions/visual_match_v1.json': jsonEncode(list)}),
    );
    final questions = await repo.loadAll();
    expect(questions.length, 1);
    expect(questions.first.id, 'vm-0001');
  });

  test('non-array top level returns empty list gracefully', () async {
    final repo = QuestionRepository(
      bundle: _FakeBundle({'assets/questions/visual_match_v1.json': '{"not": "a list"}'}),
    );
    expect(await repo.loadAll(), isEmpty);
  });

  test('invalid JSON returns empty list gracefully', () async {
    final repo = QuestionRepository(
      bundle: _FakeBundle({'assets/questions/visual_match_v1.json': '{{{'}),
    );
    expect(await repo.loadAll(), isEmpty);
  });
}
