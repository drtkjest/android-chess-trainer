import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/board_annotations.dart';

/// Converts a chess [Square] to its center pixel offset on an 8x8 board.
Offset squareCenter(Square square, double squareSize, Side orientation) {
  final col = orientation == Side.white ? square.file.value : 7 - square.file.value;
  final row = orientation == Side.white ? 7 - square.rank.value : square.rank.value;
  return Offset((col + 0.5) * squareSize, (row + 0.5) * squareSize);
}

/// Converts a chess [Square] to its bounding rectangle on an 8x8 board.
Rect squareRect(Square square, double squareSize, Side orientation) {
  final col = orientation == Side.white ? square.file.value : 7 - square.file.value;
  final row = orientation == Side.white ? 7 - square.rank.value : square.rank.value;
  return Rect.fromLTWH(col * squareSize, row * squareSize, squareSize, squareSize);
}

/// Paints translucent square fills (green/red) underneath the chess pieces
/// so pieces remain crisp and easy to read.
class SquareFillPainter extends CustomPainter {
  const SquareFillPainter({
    required this.marks,
    required this.orientation,
  });

  final Map<Square, SquareMark> marks;
  final Side orientation;

  @override
  void paint(Canvas canvas, Size size) {
    if (marks.isEmpty) return;
    final sqSize = size.width / 8;

    for (final entry in marks.entries) {
      final fill = entry.value.fill;
      if (fill == null) continue;

      final color = switch (fill) {
        SquareMarkType.greenFill => const Color(0x732ECC71),
        SquareMarkType.redFill => const Color(0x78E74C3C),
        _ => Colors.transparent,
      };

      final rect = squareRect(entry.key, sqSize, orientation);
      canvas.drawRect(rect, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant SquareFillPainter oldDelegate) =>
      oldDelegate.marks != marks || oldDelegate.orientation != orientation;
}

/// Paints symbols (dark-gray cross `×`, circle `○`) and non-overlapping
/// multi-color arrows above the chess pieces.
class BoardOverlayPainter extends CustomPainter {
  const BoardOverlayPainter({
    required this.annotations,
    required this.orientation,
    this.previewArrow,
  });

  final BoardAnnotations annotations;
  final Side orientation;
  final BoardArrow? previewArrow;

  @override
  void paint(Canvas canvas, Size size) {
    final sqSize = size.width / 8;

    // 1. Draw square symbols (× and ○).
    for (final entry in annotations.marks.entries) {
      final symbol = entry.value.symbol;
      if (symbol == null) continue;
      final rect = squareRect(entry.key, sqSize, orientation);
      if (symbol == SquareMarkType.cross) {
        _drawCross(canvas, rect, sqSize);
      } else if (symbol == SquareMarkType.circle) {
        _drawCircle(canvas, rect, sqSize);
      }
    }

    // 2. Collect arrows to draw (committed + optional live drag preview).
    final allArrows = [
      ...annotations.arrows,
      if (previewArrow != null &&
          !annotations.arrows.any((a) => a.sameVector(previewArrow!)))
        previewArrow!,
    ];

    // 3. Draw arrows with automatic lateral offset to prevent overlaps
    //    between opposite arrows (A→B & B→A) and collinear overlapping arrows.
    for (int i = 0; i < allArrows.length; i++) {
      final arrow = allArrows[i];
      final isPreview = previewArrow != null &&
          identical(arrow, previewArrow) &&
          !annotations.arrows.contains(arrow);

      final lateralShift = _computeLateralOffset(arrow, i, allArrows, sqSize);
      _drawArrow(
        canvas,
        arrow,
        sqSize,
        lateralShift: lateralShift,
        opacity: isPreview ? 0.58 : 0.88,
      );
    }
  }

  double _computeLateralOffset(
    BoardArrow arrow,
    int index,
    List<BoardArrow> allArrows,
    double sqSize,
  ) {
    // Opposite arrow pair (e.g. e2→e4 and e4→e2): shift each arrow to its right side.
    final hasOpposite = allArrows.any((other) => other.isOppositeOf(arrow));
    if (hasOpposite) {
      return sqSize * 0.13;
    }

    // Collinear same-direction overlap (e.g. e2→e4 and e2→e6 on the same ray):
    // give the second arrow a gentle offset so neither hides the other.
    final dx1 = arrow.to.file.value - arrow.from.file.value;
    final dy1 = arrow.to.rank.value - arrow.from.rank.value;

    int overlapOrder = 0;
    for (int j = 0; j < index; j++) {
      final other = allArrows[j];
      if (_areCollinearOverlapping(arrow, other, dx1, dy1)) {
        overlapOrder++;
      }
    }
    if (overlapOrder > 0) {
      final sign = overlapOrder.isOdd ? 1.0 : -1.0;
      final tier = (overlapOrder + 1) ~/ 2;
      return sign * sqSize * 0.15 * tier;
    }

    return 0.0;
  }

  bool _areCollinearOverlapping(
    BoardArrow a,
    BoardArrow b,
    int dx1,
    int dy1,
  ) {
    final dx2 = b.to.file.value - b.from.file.value;
    final dy2 = b.to.rank.value - b.from.rank.value;

    // Cross product == 0 means parallel directions.
    if (dx1 * dy2 - dy1 * dx2 != 0) return false;

    // Check b.from lies on the same infinite line as a.
    final rx = b.from.file.value - a.from.file.value;
    final ry = b.from.rank.value - a.from.rank.value;
    if (dx1 * ry - dy1 * rx != 0) return false;

    // Check bounding-box projection overlap along primary axis.
    if (dx1 != 0) {
      final aMin = math.min(a.from.file.value, a.to.file.value);
      final aMax = math.max(a.from.file.value, a.to.file.value);
      final bMin = math.min(b.from.file.value, b.to.file.value);
      final bMax = math.max(b.from.file.value, b.to.file.value);
      return aMin < bMax && bMin < aMax;
    } else {
      final aMin = math.min(a.from.rank.value, a.to.rank.value);
      final aMax = math.max(a.from.rank.value, a.to.rank.value);
      final bMin = math.min(b.from.rank.value, b.to.rank.value);
      final bMax = math.max(b.from.rank.value, b.to.rank.value);
      return aMin < bMax && bMin < aMax;
    }
  }

  void _drawArrow(
    Canvas canvas,
    BoardArrow arrow,
    double sqSize, {
    required double lateralShift,
    required double opacity,
  }) {
    final rawStart = squareCenter(arrow.from, sqSize, orientation);
    final rawEnd = squareCenter(arrow.to, sqSize, orientation);
    final delta = rawEnd - rawStart;
    final length = delta.distance;
    if (length < 1) return;

    final dir = delta / length;
    // Unit perpendicular pointing to the right of the arrow direction.
    final perp = Offset(-dir.dy, dir.dx);
    final shift = perp * lateralShift;

    // Slight inset from square centers so arrow doesn't obscure piece center completely.
    final start = rawStart + dir * (sqSize * 0.16) + shift;
    final tip = rawEnd - dir * (sqSize * 0.10) + shift;

    final headLength = sqSize * 0.36;
    final headHalfWidth = sqSize * 0.24;
    final shaftHalfWidth = sqSize * 0.095;
    final shaftEnd = tip - dir * headLength;

    final path = Path()
      ..moveTo(start.dx + perp.dx * shaftHalfWidth, start.dy + perp.dy * shaftHalfWidth)
      ..lineTo(shaftEnd.dx + perp.dx * shaftHalfWidth, shaftEnd.dy + perp.dy * shaftHalfWidth)
      ..lineTo(shaftEnd.dx + perp.dx * headHalfWidth, shaftEnd.dy + perp.dy * headHalfWidth)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(shaftEnd.dx - perp.dx * headHalfWidth, shaftEnd.dy - perp.dy * headHalfWidth)
      ..lineTo(shaftEnd.dx - perp.dx * shaftHalfWidth, shaftEnd.dy - perp.dy * shaftHalfWidth)
      ..lineTo(start.dx - perp.dx * shaftHalfWidth, start.dy - perp.dy * shaftHalfWidth)
      ..close();

    // Subtle halo outline keeps overlapping/crossing arrows crisp and distinct.
    final outlinePaint = Paint()
      ..color = Colors.black.withValues(alpha: opacity * 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeJoin = StrokeJoin.round;

    final fillPaint = Paint()
      ..color = arrow.color.color.withValues(alpha: opacity)
      ..style = PaintingStyle.fill;

    canvas.drawPath(path, outlinePaint);
    canvas.drawPath(path, fillPaint);
  }

  void _drawCross(Canvas canvas, Rect rect, double sqSize) {
    final inset = sqSize * 0.22;
    final p1 = Offset(rect.left + inset, rect.top + inset);
    final p2 = Offset(rect.right - inset, rect.bottom - inset);
    final p3 = Offset(rect.right - inset, rect.top + inset);
    final p4 = Offset(rect.left + inset, rect.bottom - inset);

    final haloPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.55)
      ..strokeWidth = sqSize * 0.15
      ..strokeCap = StrokeCap.round;

    final crossPaint = Paint()
      ..color = const Color(0xE63A3F47) // Dark gray
      ..strokeWidth = sqSize * 0.105
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(p1, p2, haloPaint);
    canvas.drawLine(p3, p4, haloPaint);
    canvas.drawLine(p1, p2, crossPaint);
    canvas.drawLine(p3, p4, crossPaint);
  }

  void _drawCircle(Canvas canvas, Rect rect, double sqSize) {
    final center = rect.center;
    final radius = sqSize * 0.34;

    final haloPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = sqSize * 0.14;

    final circlePaint = Paint()
      ..color = const Color(0xE63A3F47) // Dark gray
      ..style = PaintingStyle.stroke
      ..strokeWidth = sqSize * 0.095;

    canvas.drawCircle(center, radius, haloPaint);
    canvas.drawCircle(center, radius, circlePaint);
  }

  @override
  bool shouldRepaint(covariant BoardOverlayPainter oldDelegate) =>
      oldDelegate.annotations != annotations ||
      oldDelegate.orientation != orientation ||
      oldDelegate.previewArrow != previewArrow;
}
