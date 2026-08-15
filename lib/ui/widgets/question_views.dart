import 'package:flutter/material.dart';

import '../../models/question.dart';
import 'cube_figure_view.dart';

/// Renders the prompt portion of a question, dispatching on payload type.
Widget questionPromptView(Question question, {double size = 220}) {
  final payload = question.payload;
  if (payload is VisualMatchPayload) {
    return CubeFigureView(
      cubes: payload.baseCubes,
      rotation: payload.promptRotation,
      size: size,
    );
  }
  // Math (Phase 6) renders a text prompt here.
  return const SizedBox.shrink();
}

/// Renders a single answer choice (0-based [index]), dispatching on type.
Widget questionChoiceView(Question question, int index, {double size = 150}) {
  final payload = question.payload;
  if (payload is VisualMatchPayload) {
    final choice = payload.choices[index];
    return CubeFigureView(
      cubes: choice.cubes,
      rotation: choice.rotation,
      size: size,
    );
  }
  // Math (Phase 6) renders a text choice here.
  return const SizedBox.shrink();
}

/// Letter label for a choice index (A, B, C, D, ...).
String choiceLabel(int index) => String.fromCharCode(65 + index);
