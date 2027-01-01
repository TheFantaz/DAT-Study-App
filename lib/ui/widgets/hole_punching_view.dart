import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/question.dart';

/// Renders a progressive, DAT-style Hole Punching prompt strip using pure
/// Flutter [CustomPaint] and exact Sutherland-Hodgman polygon folding.
///
/// Displays one frame per fold step in [folds] (showing the previous state in
/// dashed gray, the fold crease in dashed blue-slate, and the newly folded
/// stack shaded by exact layer depth), followed by a final punch frame marking
/// every cell in [punches] with a bold solid circle.
///
/// When [highlightAnswer] is `true` (review mode only), an amber-bordered
/// unfolded 4×4 summary frame is rendered below the strip showing
/// [answerHoles] and faint fold crease lines.
class HolePunchingPromptView extends StatelessWidget {
  final List<FoldStep> folds;
  final List<GridCell> punches;

  /// Maximum width hint for the strip layout. Scales down cleanly inside
  /// narrower or height-constrained parents without overflowing.
  final double size;

  /// Shows the unfolded answer reveal frame below the strip when `true`.
  final bool highlightAnswer;

  /// Optional unfolded hole coordinates shown only when [highlightAnswer] is `true`.
  final List<GridCell> answerHoles;

  const HolePunchingPromptView({
    super.key,
    required this.folds,
    required this.punches,
    this.size = 320,
    this.highlightAnswer = false,
    this.answerHoles = const [],
  });

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final palette = brightness == Brightness.dark
        ? _HolePunchPalette.dark
        : _HolePunchPalette.light;

    final frameCount = folds.length + 1;
    const gapRatio = 0.22;
    const padX = 6.0;
    const padY = 6.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.hasBoundedWidth && constraints.maxWidth.isFinite
            ? math.min(constraints.maxWidth, size)
            : size;
        final safeMaxW = math.max(80.0, maxW);
        final totalUnits = frameCount + (frameCount - 1) * gapRatio;
        final rawFrameSide = (safeMaxW - 2 * padX) / totalUnits;
        final frameSide = rawFrameSide.clamp(24.0, 112.0).toDouble();
        final gap = frameSide * gapRatio;
        final stripW = frameCount * frameSide + (frameCount - 1) * gap + 2 * padX;
        final stripH = frameSide + 2 * padY;

        final strip = CustomPaint(
          size: Size(stripW, stripH),
          painter: _HolePunchStripPainter(
            folds: folds,
            punches: punches,
            palette: palette,
            frameSide: frameSide,
            gap: gap,
            padX: padX,
            padY: padY,
          ),
        );

        Widget content = strip;
        if (highlightAnswer) {
          final revealSide = frameSide.clamp(68.0, 108.0).toDouble();
          content = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              strip,
              const SizedBox(height: 10),
              _UnfoldedAnswerCard(
                folds: folds,
                answerHoles: answerHoles,
                side: revealSide,
                palette: palette,
              ),
            ],
          );
        }

        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.center,
          child: content,
        );
      },
    );
  }
}

class _UnfoldedAnswerCard extends StatelessWidget {
  final List<FoldStep> folds;
  final List<GridCell> answerHoles;
  final double side;
  final _HolePunchPalette palette;

  const _UnfoldedAnswerCard({
    required this.folds,
    required this.answerHoles,
    required this.side,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: palette.revealBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.revealBorder, width: 1.5),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Unfolded Result',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
              color: palette.revealLabel,
            ),
          ),
          const SizedBox(height: 6),
          CustomPaint(
            size: Size.square(side),
            painter: _HolePunchUnfoldedRevealPainter(
              folds: folds,
              holes: answerHoles,
              palette: palette,
            ),
          ),
        ],
      ),
    );
  }
}

/// Renders a single 4×4 DAT-style Hole Punching answer choice square with
/// faint alignment guides and bold solid circles at each coordinate in [holes].
class HolePunchingChoiceView extends StatelessWidget {
  final List<GridCell> holes;
  final double size;

  const HolePunchingChoiceView({
    super.key,
    required this.holes,
    this.size = 76,
  });

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final palette = brightness == Brightness.dark
        ? _HolePunchPalette.dark
        : _HolePunchPalette.light;

    return LayoutBuilder(
      builder: (context, constraints) {
        var dim = size;
        if (constraints.hasBoundedWidth && constraints.maxWidth.isFinite) {
          dim = math.min(dim, constraints.maxWidth);
        }
        if (constraints.hasBoundedHeight && constraints.maxHeight.isFinite) {
          dim = math.min(dim, constraints.maxHeight);
        }
        dim = math.max(16.0, dim);

        return SizedBox.square(
          dimension: dim,
          child: CustomPaint(
            painter: _HolePunchChoicePainter(
              holes: holes,
              palette: palette,
            ),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Painters
// ---------------------------------------------------------------------------

class _HolePunchStripPainter extends CustomPainter {
  final List<FoldStep> folds;
  final List<GridCell> punches;
  final _HolePunchPalette palette;
  final double frameSide;
  final double gap;
  final double padX;
  final double padY;

  const _HolePunchStripPainter({
    required this.folds,
    required this.punches,
    required this.palette,
    required this.frameSide,
    required this.gap,
    required this.padX,
    required this.padY,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final states = _simulateFoldStates(folds);
    final bounds = _computeBounds(states);
    final span = math.max(bounds.width, bounds.height);
    if (span <= 0) return;

    final scale = frameSide / span;
    final midX = bounds.center.dx;
    final midY = bounds.center.dy;

    final borderStroke = (frameSide * 0.017).clamp(1.0, 1.55).toDouble();
    final dashStroke = (frameSide * 0.012).clamp(0.85, 1.2).toDouble();
    final creaseStroke = (frameSide * 0.015).clamp(1.0, 1.4).toDouble();
    final gridStroke = (frameSide * 0.008).clamp(0.5, 0.8).toDouble();
    final cellPx = scale;
    final dotRadius = (cellPx * 0.065).clamp(0.7, 1.3).toDouble();
    final punchRadius = cellPx * 0.29;
    final dashLen = (frameSide * 0.042).clamp(2.2, 3.8).toDouble();
    final dashGap = (frameSide * 0.032).clamp(1.8, 3.0).toDouble();

    final frameCount = folds.length + 1;

    for (var i = 0; i < frameCount; i++) {
      final frameLeft = padX + i * (frameSide + gap);
      final frameCenter = Offset(frameLeft + frameSide / 2, padY + frameSide / 2);

      Offset toCanvas(Offset p) => Offset(
            frameCenter.dx + (p.dx - midX) * scale,
            frameCenter.dy + (p.dy - midY) * scale,
          );

      final isPunchFrame = i == folds.length;
      final curLayers = isPunchFrame ? states.last : states[i + 1];
      final prevLayers = isPunchFrame ? null : states[i];
      final fold = isPunchFrame ? null : folds[i];

      // 1. Subtle 4×4 square reference border + faint background grid.
      final refRect = Rect.fromPoints(
        toCanvas(const Offset(0, 0)),
        toCanvas(const Offset(4, 4)),
      );
      _drawGridLines(
        canvas,
        refRect,
        color: palette.refGridLine,
        strokeWidth: gridStroke,
      );
      _drawDashedRect(
        canvas,
        refRect,
        color: palette.refBorder,
        strokeWidth: dashStroke * 0.9,
        dashLen: dashLen,
        gapLen: dashGap,
      );

      // 2. Previous state dashed outline (on fold frames only).
      if (prevLayers != null) {
        final prevPaint = Paint()
          ..color = palette.prevOutline
          ..style = PaintingStyle.stroke
          ..strokeWidth = dashStroke
          ..strokeCap = StrokeCap.round;
        for (final poly in prevLayers) {
          _drawDashedPolygon(
            canvas,
            poly,
            toCanvas,
            prevPaint,
            dashLen: dashLen,
            gapLen: dashGap,
          );
        }
      }

      // 3. Solid current folded paper base (opaque) + translucent per-layer
      //    tint so 1, 2, 3, 4+ overlapping layers show crisp depth.
      final layerPaths = [for (final poly in curLayers) _buildPath(poly, toCanvas)];
      final baseFill = Paint()
        ..color = palette.paperBase
        ..style = PaintingStyle.fill;
      final layerTint = Paint()
        ..color = palette.paperLayerTint
        ..style = PaintingStyle.fill;

      for (final path in layerPaths) {
        canvas.drawPath(path, baseFill);
      }
      for (final path in layerPaths) {
        canvas.drawPath(path, layerTint);
      }

      // 4. Faint 4×4 alignment grid lines and cell-center dots inside paper
      //    so exact row/column coordinates read effortlessly.
      _drawPaperAlignmentHints(
        canvas,
        refRect: refRect,
        layerPaths: layerPaths,
        toCanvas: toCanvas,
        lineColor: palette.paperGridLine,
        dotColor: palette.paperGuideDot,
        strokeWidth: gridStroke,
        dotRadius: dotRadius,
      );

      // 5. Crisp dark border around every current folded layer polygon.
      final borderPaint = Paint()
        ..color = palette.paperBorder
        ..style = PaintingStyle.stroke
        ..strokeWidth = borderStroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round;
      for (final path in layerPaths) {
        canvas.drawPath(path, borderPaint);
      }

      // 6. Subtle blue-slate directional crease line on fold frames.
      if (fold != null) {
        final seg = _creaseSegment(fold, const Rect.fromLTWH(0, 0, 4, 4));
        if (seg != null) {
          final creasePaint = Paint()
            ..color = palette.creaseLine
            ..style = PaintingStyle.stroke
            ..strokeWidth = creaseStroke
            ..strokeCap = StrokeCap.round;
          _drawDashedLine(
            canvas,
            toCanvas(seg.$1),
            toCanvas(seg.$2),
            creasePaint,
            dashLen: dashLen * 1.15,
            gapLen: dashGap * 0.85,
          );
        }
      }

      // 7. Bold solid black punch circles on the final frame.
      if (isPunchFrame && punches.isNotEmpty) {
        final punchPaint = Paint()
          ..color = palette.punchFill
          ..style = PaintingStyle.fill;
        for (final p in punches) {
          if (p.row < 0 || p.row > 3 || p.col < 0 || p.col > 3) continue;
          final c = toCanvas(Offset(p.col + 0.5, p.row + 0.5));
          canvas.drawCircle(c, punchRadius, punchPaint);
        }
      }

      // 8. Connecting arrow to the next frame.
      if (i < frameCount - 1) {
        final arrowStartX = frameLeft + frameSide + gap * 0.22;
        final arrowEndX = frameLeft + frameSide + gap * 0.78;
        final arrowY = padY + frameSide / 2;
        _drawArrow(
          canvas,
          Offset(arrowStartX, arrowY),
          Offset(arrowEndX, arrowY),
          color: palette.arrow,
          strokeWidth: (frameSide * 0.018).clamp(1.1, 1.6).toDouble(),
          headSize: (gap * 0.24).clamp(3.0, 5.0).toDouble(),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _HolePunchStripPainter oldDelegate) =>
      oldDelegate.palette != palette ||
      oldDelegate.frameSide != frameSide ||
      oldDelegate.gap != gap ||
      oldDelegate.padX != padX ||
      oldDelegate.padY != padY ||
      !_listEquals(oldDelegate.folds, folds) ||
      !_listEquals(oldDelegate.punches, punches);
}

class _HolePunchUnfoldedRevealPainter extends CustomPainter {
  final List<FoldStep> folds;
  final List<GridCell> holes;
  final _HolePunchPalette palette;

  const _HolePunchUnfoldedRevealPainter({
    required this.folds,
    required this.holes,
    required this.palette,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final pad = size.shortestSide * 0.05;
    final side = math.max(1.0, size.shortestSide - 2 * pad);
    final rect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: side,
      height: side,
    );
    final cellSize = side / 4.0;

    Offset toCanvas(Offset p) =>
        Offset(rect.left + p.dx * cellSize, rect.top + p.dy * cellSize);

    // Paper sheet fill.
    canvas.drawRect(rect, Paint()..color = palette.choicePaper);

    // Faint 4×4 alignment grid lines.
    _drawGridLines(
      canvas,
      rect,
      color: palette.choiceGridLine,
      strokeWidth: (side * 0.009).clamp(0.55, 0.9).toDouble(),
    );

    // Faint cell-center guide dots.
    final dotPaint = Paint()..color = palette.choiceGuideDot;
    final dotRadius = (cellSize * 0.065).clamp(0.7, 1.3).toDouble();
    for (var r = 0; r < 4; r++) {
      for (var c = 0; c < 4; c++) {
        canvas.drawCircle(toCanvas(Offset(c + 0.5, r + 0.5)), dotRadius, dotPaint);
      }
    }

    // Faint dashed fold crease lines showing symmetry axes.
    final creasePaint = Paint()
      ..color = palette.revealCrease
      ..style = PaintingStyle.stroke
      ..strokeWidth = (side * 0.014).clamp(0.9, 1.25).toDouble()
      ..strokeCap = StrokeCap.round;
    final dashLen = (side * 0.045).clamp(2.4, 4.0).toDouble();
    final dashGap = (side * 0.035).clamp(1.8, 3.0).toDouble();
    for (final fold in folds) {
      final seg = _creaseSegment(fold, const Rect.fromLTWH(0, 0, 4, 4));
      if (seg != null) {
        _drawDashedLine(
          canvas,
          toCanvas(seg.$1),
          toCanvas(seg.$2),
          creasePaint,
          dashLen: dashLen,
          gapLen: dashGap,
        );
      }
    }

    // Crisp outer border.
    canvas.drawRect(
      rect,
      Paint()
        ..color = palette.revealBorder
        ..style = PaintingStyle.stroke
        ..strokeWidth = (side * 0.018).clamp(1.1, 1.6).toDouble(),
    );

    // Unfolded result holes.
    final holeRadius = cellSize * 0.29;
    final holePaint = Paint()
      ..color = palette.punchFill
      ..style = PaintingStyle.fill;
    final ringPaint = Paint()
      ..color = palette.revealBorder
      ..style = PaintingStyle.stroke
      ..strokeWidth = (side * 0.015).clamp(1.0, 1.5).toDouble();

    for (final h in holes) {
      if (h.row < 0 || h.row > 3 || h.col < 0 || h.col > 3) continue;
      final center = toCanvas(Offset(h.col + 0.5, h.row + 0.5));
      canvas.drawCircle(center, holeRadius, holePaint);
      canvas.drawCircle(center, holeRadius, ringPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _HolePunchUnfoldedRevealPainter oldDelegate) =>
      oldDelegate.palette != palette ||
      !_listEquals(oldDelegate.folds, folds) ||
      !_listEquals(oldDelegate.holes, holes);
}

class _HolePunchChoicePainter extends CustomPainter {
  final List<GridCell> holes;
  final _HolePunchPalette palette;

  const _HolePunchChoicePainter({
    required this.holes,
    required this.palette,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final pad = (size.shortestSide * 0.06).clamp(2.0, 5.0).toDouble();
    final side = math.max(1.0, size.shortestSide - 2 * pad);
    final rect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: side,
      height: side,
    );
    final cellSize = side / 4.0;

    // Clean bright paper square.
    canvas.drawRect(rect, Paint()..color = palette.choicePaper);

    // Faint 4×4 internal grid lines.
    _drawGridLines(
      canvas,
      rect,
      color: palette.choiceGridLine,
      strokeWidth: (side * 0.01).clamp(0.5, 0.85).toDouble(),
    );

    // Subtle cell-center guide dots for rapid row/column reading.
    final dotPaint = Paint()..color = palette.choiceGuideDot;
    final dotRadius = (cellSize * 0.07).clamp(0.7, 1.35).toDouble();
    for (var r = 0; r < 4; r++) {
      for (var c = 0; c < 4; c++) {
        canvas.drawCircle(
          Offset(rect.left + (c + 0.5) * cellSize, rect.top + (r + 0.5) * cellSize),
          dotRadius,
          dotPaint,
        );
      }
    }

    // Crisp outer border.
    canvas.drawRect(
      rect,
      Paint()
        ..color = palette.paperBorder
        ..style = PaintingStyle.stroke
        ..strokeWidth = (side * 0.021).clamp(1.1, 1.7).toDouble()
        ..strokeJoin = StrokeJoin.miter,
    );

    // Bold solid black punch circles.
    final holeRadius = cellSize * 0.30;
    final holePaint = Paint()
      ..color = palette.punchFill
      ..style = PaintingStyle.fill;
    for (final h in holes) {
      if (h.row < 0 || h.row > 3 || h.col < 0 || h.col > 3) continue;
      final center = Offset(
        rect.left + (h.col + 0.5) * cellSize,
        rect.top + (h.row + 0.5) * cellSize,
      );
      canvas.drawCircle(center, holeRadius, holePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _HolePunchChoicePainter oldDelegate) =>
      oldDelegate.palette != palette || !_listEquals(oldDelegate.holes, holes);
}

// ---------------------------------------------------------------------------
// Exact Sutherland-Hodgman polygon folding simulation
// ---------------------------------------------------------------------------

const double _eps = 1e-6;

/// Returns `[state_0, state_1, ..., state_N]` where `state_0` is the initial
/// `[0,0]..[4,4]` square and `state_{i+1}` holds all polygon layers after
/// applying `folds[i]`.
List<List<List<Offset>>> _simulateFoldStates(List<FoldStep> folds) {
  final initial = <Offset>[
    const Offset(0, 0),
    const Offset(4, 0),
    const Offset(4, 4),
    const Offset(0, 4),
  ];
  final states = <List<List<Offset>>>[
    [initial],
  ];

  var current = <List<Offset>>[initial];
  for (final fold in folds) {
    final next = <List<Offset>>[];
    final movingReflected = <List<Offset>>[];

    for (final poly in current) {
      // Signed line value d(p): moving side is d < 0 when fromNegative is true,
      // otherwise d > 0.
      final stationarySign = fold.fromNegative ? 1.0 : -1.0;
      final movingSign = -stationarySign;

      final stationary = _clipHalfPlane(
        poly,
        (p) => stationarySign * _signedDistance(fold, p),
      );
      if (stationary != null) {
        next.add(stationary);
      }

      final moving = _clipHalfPlane(
        poly,
        (p) => movingSign * _signedDistance(fold, p),
      );
      if (moving != null) {
        // Reflecting reverses polygon orientation; reverse vertex order so all
        // layers keep consistent winding (prevents nonZero clip cancellation).
        movingReflected.add([
          for (final v in moving.reversed) _reflect(fold, v),
        ]);
      }
    }

    // Stack reflected moving layers on top of stationary layers.
    next.addAll(movingReflected);
    current = next;
    states.add(current);
  }
  return states;
}

/// Evaluates the crease's signed line function matching `lib/models/question.dart`.
double _signedDistance(FoldStep fold, Offset p) {
  final off = fold.offset.toDouble();
  return switch (fold.type) {
    'vertical' => p.dx - off,
    'horizontal' => p.dy - off,
    'diag_main' => p.dy - p.dx - off,
    'diag_anti' => p.dx + p.dy - off,
    _ => 0.0,
  };
}

/// Reflects [p] exactly across the crease line of [fold].
Offset _reflect(FoldStep fold, Offset p) {
  final off = fold.offset.toDouble();
  return switch (fold.type) {
    'vertical' => Offset(2 * off - p.dx, p.dy),
    'horizontal' => Offset(p.dx, 2 * off - p.dy),
    'diag_main' => Offset(p.dy - off, p.dx + off),
    'diag_anti' => Offset(off - p.dy, off - p.dx),
    _ => p,
  };
}

/// Sutherland-Hodgman clip of convex polygon [poly] against half-plane
/// `signedFn(p) >= 0`. Returns `null` when degenerate.
List<Offset>? _clipHalfPlane(
  List<Offset> poly,
  double Function(Offset p) signedFn,
) {
  if (poly.length < 3) return null;
  final out = <Offset>[];

  for (var i = 0; i < poly.length; i++) {
    final a = poly[i];
    final b = poly[(i + 1) % poly.length];
    final sa = signedFn(a);
    final sb = signedFn(b);
    final inA = sa >= -_eps;
    final inB = sb >= -_eps;

    if (inA && inB) {
      out.add(b);
    } else if (inA && !inB) {
      final denom = sa - sb;
      if (denom.abs() > _eps) {
        final t = (sa / denom).clamp(0.0, 1.0);
        out.add(Offset(a.dx + (b.dx - a.dx) * t, a.dy + (b.dy - a.dy) * t));
      }
    } else if (!inA && inB) {
      final denom = sa - sb;
      if (denom.abs() > _eps) {
        final t = (sa / denom).clamp(0.0, 1.0);
        out.add(Offset(a.dx + (b.dx - a.dx) * t, a.dy + (b.dy - a.dy) * t));
      }
      out.add(b);
    }
  }

  // Deduplicate consecutive near-identical vertices.
  final cleaned = <Offset>[];
  for (final v in out) {
    if (cleaned.isEmpty || (v - cleaned.last).distance > _eps) {
      cleaned.add(v);
    }
  }
  if (cleaned.length >= 2 && (cleaned.first - cleaned.last).distance <= _eps) {
    cleaned.removeLast();
  }
  if (cleaned.length < 3 || _polygonArea(cleaned) <= _eps) {
    return null;
  }
  return cleaned;
}

double _polygonArea(List<Offset> poly) {
  var sum = 0.0;
  for (var i = 0; i < poly.length; i++) {
    final a = poly[i];
    final b = poly[(i + 1) % poly.length];
    sum += a.dx * b.dy - b.dx * a.dy;
  }
  return sum.abs() * 0.5;
}

/// Computes square bounds containing `[0, 4] × [0, 4]` and all layer vertices.
Rect _computeBounds(List<List<List<Offset>>> states) {
  var minX = 0.0;
  var minY = 0.0;
  var maxX = 4.0;
  var maxY = 4.0;

  for (final layers in states) {
    for (final poly in layers) {
      for (final p in poly) {
        if (p.dx < minX) minX = p.dx;
        if (p.dx > maxX) maxX = p.dx;
        if (p.dy < minY) minY = p.dy;
        if (p.dy > maxY) maxY = p.dy;
      }
    }
  }
  return Rect.fromLTRB(minX, minY, maxX, maxY);
}

/// Clips the infinite crease line of [fold] to [bounds] using Liang-Barsky-style
/// edge intersections.
(Offset, Offset)? _creaseSegment(FoldStep fold, Rect bounds) {
  final off = fold.offset.toDouble();
  final candidates = <Offset>[];

  void addIfInside(double x, double y) {
    if (x >= bounds.left - _eps &&
        x <= bounds.right + _eps &&
        y >= bounds.top - _eps &&
        y <= bounds.bottom + _eps) {
      final p = Offset(
        x.clamp(bounds.left, bounds.right).toDouble(),
        y.clamp(bounds.top, bounds.bottom).toDouble(),
      );
      if (candidates.every((c) => (c - p).distance > 1e-5)) {
        candidates.add(p);
      }
    }
  }

  switch (fold.type) {
    case 'vertical':
      addIfInside(off, bounds.top);
      addIfInside(off, bounds.bottom);
    case 'horizontal':
      addIfInside(bounds.left, off);
      addIfInside(bounds.right, off);
    case 'diag_main':
      // y - x = off => y = x + off, x = y - off
      addIfInside(bounds.left, bounds.left + off);
      addIfInside(bounds.right, bounds.right + off);
      addIfInside(bounds.top - off, bounds.top);
      addIfInside(bounds.bottom - off, bounds.bottom);
    case 'diag_anti':
      // x + y = off => y = off - x, x = off - y
      addIfInside(bounds.left, off - bounds.left);
      addIfInside(bounds.right, off - bounds.right);
      addIfInside(off - bounds.top, bounds.top);
      addIfInside(off - bounds.bottom, bounds.bottom);
    default:
      return null;
  }

  if (candidates.length < 2) return null;
  // Pick the two farthest intersections.
  var p0 = candidates[0];
  var p1 = candidates[1];
  var best = (p1 - p0).distance;
  for (var i = 0; i < candidates.length; i++) {
    for (var j = i + 1; j < candidates.length; j++) {
      final d = (candidates[j] - candidates[i]).distance;
      if (d > best) {
        best = d;
        p0 = candidates[i];
        p1 = candidates[j];
      }
    }
  }
  return best > 1e-5 ? (p0, p1) : null;
}

// ---------------------------------------------------------------------------
// Drawing helpers
// ---------------------------------------------------------------------------

Path _buildPath(List<Offset> poly, Offset Function(Offset) toCanvas) {
  final path = Path();
  final first = toCanvas(poly[0]);
  path.moveTo(first.dx, first.dy);
  for (var i = 1; i < poly.length; i++) {
    final p = toCanvas(poly[i]);
    path.lineTo(p.dx, p.dy);
  }
  path.close();
  return path;
}

void _drawGridLines(
  Canvas canvas,
  Rect rect, {
  required Color color,
  required double strokeWidth,
}) {
  final paint = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = strokeWidth;
  final stepX = rect.width / 4.0;
  final stepY = rect.height / 4.0;
  for (var i = 1; i < 4; i++) {
    final x = rect.left + i * stepX;
    canvas.drawLine(Offset(x, rect.top), Offset(x, rect.bottom), paint);
    final y = rect.top + i * stepY;
    canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), paint);
  }
}

void _drawPaperAlignmentHints(
  Canvas canvas, {
  required Rect refRect,
  required List<Path> layerPaths,
  required Offset Function(Offset) toCanvas,
  required Color lineColor,
  required Color dotColor,
  required double strokeWidth,
  required double dotRadius,
}) {
  if (layerPaths.isEmpty) return;

  final clip = Path();
  for (final p in layerPaths) {
    clip.addPath(p, Offset.zero);
  }

  canvas.save();
  canvas.clipPath(clip);
  _drawGridLines(
    canvas,
    refRect,
    color: lineColor,
    strokeWidth: strokeWidth,
  );
  final dotPaint = Paint()..color = dotColor;
  for (var r = 0; r < 4; r++) {
    for (var c = 0; c < 4; c++) {
      canvas.drawCircle(toCanvas(Offset(c + 0.5, r + 0.5)), dotRadius, dotPaint);
    }
  }
  canvas.restore();
}

void _drawDashedRect(
  Canvas canvas,
  Rect rect, {
  required Color color,
  required double strokeWidth,
  required double dashLen,
  required double gapLen,
}) {
  final paint = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = strokeWidth
    ..strokeCap = StrokeCap.round;
  final corners = [
    rect.topLeft,
    rect.topRight,
    rect.bottomRight,
    rect.bottomLeft,
  ];
  for (var i = 0; i < 4; i++) {
    _drawDashedLine(
      canvas,
      corners[i],
      corners[(i + 1) % 4],
      paint,
      dashLen: dashLen,
      gapLen: gapLen,
    );
  }
}

void _drawDashedPolygon(
  Canvas canvas,
  List<Offset> poly,
  Offset Function(Offset) toCanvas,
  Paint paint, {
  required double dashLen,
  required double gapLen,
}) {
  for (var i = 0; i < poly.length; i++) {
    _drawDashedLine(
      canvas,
      toCanvas(poly[i]),
      toCanvas(poly[(i + 1) % poly.length]),
      paint,
      dashLen: dashLen,
      gapLen: gapLen,
    );
  }
}

void _drawDashedLine(
  Canvas canvas,
  Offset start,
  Offset end,
  Paint paint, {
  required double dashLen,
  required double gapLen,
}) {
  final delta = end - start;
  final totalLen = delta.distance;
  if (totalLen <= _eps) return;

  final dir = delta / totalLen;
  final step = dashLen + gapLen;
  var dist = 0.0;
  while (dist < totalLen) {
    final segEnd = math.min(dist + dashLen, totalLen);
    canvas.drawLine(start + dir * dist, start + dir * segEnd, paint);
    dist += step;
  }
}

void _drawArrow(
  Canvas canvas,
  Offset start,
  Offset end, {
  required Color color,
  required double strokeWidth,
  required double headSize,
}) {
  final paint = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = strokeWidth
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  canvas.drawLine(start, end, paint);
  final head = Path()
    ..moveTo(end.dx - headSize, end.dy - headSize * 0.72)
    ..lineTo(end.dx, end.dy)
    ..lineTo(end.dx - headSize, end.dy + headSize * 0.72);
  canvas.drawPath(head, paint);
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

// ---------------------------------------------------------------------------
// Theme palette
// ---------------------------------------------------------------------------

class _HolePunchPalette {
  final Color refBorder;
  final Color refGridLine;
  final Color prevOutline;
  final Color paperBase;
  final Color paperLayerTint;
  final Color paperGridLine;
  final Color paperGuideDot;
  final Color paperBorder;
  final Color creaseLine;
  final Color punchFill;
  final Color arrow;
  final Color choicePaper;
  final Color choiceGridLine;
  final Color choiceGuideDot;
  final Color revealBg;
  final Color revealBorder;
  final Color revealLabel;
  final Color revealCrease;

  const _HolePunchPalette({
    required this.refBorder,
    required this.refGridLine,
    required this.prevOutline,
    required this.paperBase,
    required this.paperLayerTint,
    required this.paperGridLine,
    required this.paperGuideDot,
    required this.paperBorder,
    required this.creaseLine,
    required this.punchFill,
    required this.arrow,
    required this.choicePaper,
    required this.choiceGridLine,
    required this.choiceGuideDot,
    required this.revealBg,
    required this.revealBorder,
    required this.revealLabel,
    required this.revealCrease,
  });

  static const light = _HolePunchPalette(
    refBorder: Color(0xFF94A3B8),
    refGridLine: Color(0xFFE2E8F0),
    prevOutline: Color(0xFF64748B),
    paperBase: Color(0xFFFFFFFF),
    // ~14% cool slate per layer => distinct 1-layer #DFE3E8, 2-layer #C4CBD5,
    // 4-layer #98A5B6, keeping #0F172A punches high-contrast even on 8 layers.
    paperLayerTint: Color(0x241E3A5F),
    paperGridLine: Color(0x22334155),
    paperGuideDot: Color(0x38334155),
    paperBorder: Color(0xFF1F2937),
    creaseLine: Color(0xFF2563EB),
    punchFill: Color(0xFF0F172A),
    arrow: Color(0xFF475569),
    choicePaper: Color(0xFFFFFFFF),
    choiceGridLine: Color(0xFFE2E8F0),
    choiceGuideDot: Color(0x4764748B),
    revealBg: Color(0xFFFFFBEB),
    revealBorder: Color(0xFFD97706),
    revealLabel: Color(0xFFB45309),
    revealCrease: Color(0x88D97706),
  );

  static const dark = _HolePunchPalette(
    refBorder: Color(0xFF64748B),
    refGridLine: Color(0xFF2A3446),
    prevOutline: Color(0xFF94A3B8),
    // Keep folded paper cool-light in dark mode (matching CubeCountingFigureView)
    // so bold #0F172A punch dots stay immediately legible without glare.
    paperBase: Color(0xFFE2E8F0),
    // ~12.5% cool slate per layer => distinct 1-layer #C9D2DE, 2-layer #B4BFCE,
    // 4-layer #909FB3, matching light-mode depth separation without glare.
    paperLayerTint: Color(0x201E3A5F),
    paperGridLine: Color(0x221E293B),
    paperGuideDot: Color(0x3A1E293B),
    paperBorder: Color(0xFF0F172A),
    creaseLine: Color(0xFF3B82F6),
    punchFill: Color(0xFF0F172A),
    arrow: Color(0xFF94A3B8),
    choicePaper: Color(0xFFE2E8F0),
    choiceGridLine: Color(0xFFCBD5E1),
    choiceGuideDot: Color(0x48334155),
    revealBg: Color(0xFF2C2211),
    revealBorder: Color(0xFFF59E0B),
    revealLabel: Color(0xFFFCD34D),
    revealCrease: Color(0x99B45309),
  );
}
