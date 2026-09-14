import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dat_study_app/ui/widgets/angle_figure_view.dart';

/// Renders [painter] off-screen and returns its raw RGBA pixels.
Future<Uint8List> _renderPixels(AngleWedgePainter painter, int size) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  painter.paint(canvas, Size(size.toDouble(), size.toDouble()));
  final picture = recorder.endRecording();
  final image = await picture.toImage(size, size);
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  return data.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('rotated wedges stay inside the canvas for every measure and rotation',
      () async {
    const size = 160;
    const border = 4; // px of clearance required from every edge
    var cases = 0;

    for (final measure in [10.0, 25.0, 45.0, 90.0, 135.0, 170.0]) {
      for (final rotation in [0.0, 5.0, 37.0, 90.0, 133.0, 179.0, 233.0, 359.0]) {
        final bytes = await _renderPixels(
          AngleWedgePainter(measure: measure, rotation: rotation, color: Colors.black),
          size,
        );
        cases++;

        var ink = 0;
        var borderInk = 0;
        for (var y = 0; y < size; y++) {
          for (var x = 0; x < size; x++) {
            final alpha = bytes[(y * size + x) * 4 + 3];
            if (alpha <= 40) continue;
            ink++;
            final nearEdge = x < border ||
                y < border ||
                x >= size - border ||
                y >= size - border;
            if (nearEdge) borderInk++;
          }
        }
        expect(ink, greaterThan(50),
            reason: 'measure $measure° rot $rotation° rendered no figure');
        expect(borderInk, 0,
            reason: 'measure $measure° rot $rotation° clips the canvas edge');
      }
    }
    expect(cases, 48);
  });
}
