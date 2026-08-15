import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dat_study_app/models/geometry.dart';
import 'package:dat_study_app/ui/widgets/cube_figure_view.dart';

void main() {
  const lShape = [
    Cube(0, 0, 0),
    Cube(1, 0, 0),
    Cube(1, 1, 0),
    Cube(1, 1, 1),
  ];

  testWidgets('CubeFigureView builds and paints without throwing',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: CubeFigureView(
          cubes: lShape,
          rotation: Rotation(x: 20, y: -30, z: 0),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
  });

  test('painter produces non-blank output', () async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    CubeFigurePainter(cubes: lShape, rotation: const Rotation(x: 20, y: 60, z: 0))
        .paint(canvas, const Size(200, 200));
    final image = await recorder.endRecording().toImage(200, 200);
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    expect(data, isNotNull);

    // Count non-transparent pixels (alpha != 0).
    var painted = 0;
    final bytes = data!.buffer.asUint8List();
    for (var i = 3; i < bytes.length; i += 4) {
      if (bytes[i] != 0) painted++;
    }
    expect(painted, greaterThan(0));
  });
}
