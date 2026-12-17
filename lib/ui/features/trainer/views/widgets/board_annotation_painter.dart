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

/// Paints translucent square fills (green, red, blue, purple) underneath
/// the chess pieces so pieces remain crisp and easy to read.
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

      final (fillColor, borderColor) = switch (fill) {
        // Bright mint-emerald so it stays clearly visible even on dark-green squares.
        SquareMarkType.greenFill => (
            const Color(0x881CE88A),
            const Color(0xB30FA960),
          ),
        SquareMarkType.redFill => (
            const Color(0x80EF4444),
            const Color(0xB3C62828),
          ),
        SquareMarkType.blueFill => (
            const Color(0x803B82F6),
            const Color(0xB31D4ED8),
          ),
        SquareMarkType.purpleFill => (
            const Color(0x80A855F7),
            const Color(0xB37E22CE),
          ),
        _ => (Colors.transparent, Colors.transparent),
      };

      final rect = squareRect(entry.key, sqSize, orientation);
      canvas.drawRect(rect, Paint()..color = fillColor);

      // Subtle inner border boosts contrast against matching board squares.
      final insetRect = rect.deflate(1.2);
      canvas.drawRect(
        insetRect,
        Paint()
          ..color = borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }
  }

  @override
  bool shouldRepaint(covariant SquareFillPainter oldDelegate) =>
      oldDelegate.marks != marks || oldDelegate.orientation != orientation;
}

/// Paints symbols (dark-gray cross `×`, circle `○`) and non-overlapping
/// multi-color arrows (including L-shaped knight arrows) above the pieces.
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

    // 2. Collect arrows to draw (committed + live drag preview).
    final allArrows = [
      ...annotations.arrows,
      ?previewArrow,
    ];

    // 3. Draw arrows (L-shaped for knight moves, straight with non-overlapping
    //    offsets for all other vectors).
    for (int i = 0; i < allArrows.length; i++) {
      final arrow = allArrows[i];
      final isPreview = previewArrow != null && identical(arrow, previewArrow);

      // If preview is hovering over an existing vector with same bend, hide duplicate preview.
      if (isPreview &&
          annotations.arrows.any((a) =>
              a.sameVector(arrow) && a.resolvedElbow == arrow.resolvedElbow)) {
        continue;
      }

      final elbow = arrow.resolvedElbow;
      if (elbow != null) {
        _drawLShapedArrow(
          canvas,
          arrow,
          elbow,
          sqSize,
          opacity: isPreview ? 0.62 : 0.90,
        );
      } else {
        final lateralShift = _computeLateralOffset(arrow, i, allArrows, sqSize);
        _drawStraightArrow(
          canvas,
          arrow,
          sqSize,
          lateralShift: lateralShift,
          opacity: isPreview ? 0.60 : 0.88,
        );
      }
    }
  }

  double _computeLateralOffset(
    BoardArrow arrow,
    int index,
    List<BoardArrow> allArrows,
    double sqSize,
  ) {
    final hasOpposite = allArrows.any(
      (other) => other.resolvedElbow == null && other.isOppositeOf(arrow),
    );
    if (hasOpposite) {
      return sqSize * 0.13;
    }

    final dx1 = arrow.to.file.value - arrow.from.file.value;
    final dy1 = arrow.to.rank.value - arrow.from.rank.value;

    int overlapOrder = 0;
    for (int j = 0; j < index; j++) {
      final other = allArrows[j];
      if (other.resolvedElbow != null) continue;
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
    if (dx1 * dy2 - dy1 * dx2 != 0) return false;

    final rx = b.from.file.value - a.from.file.value;
    final ry = b.from.rank.value - a.from.rank.value;
    if (dx1 * ry - dy1 * rx != 0) return false;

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

  /// Draws a clean unified L-shaped arrow (`from -> elbow -> to`) with rounded
  /// 90° corners and a crisp solid thin black outline around the entire shape.
  void _drawLShapedArrow(
    Canvas canvas,
    BoardArrow arrow,
    Square elbowSquare,
    double sqSize, {
    required double opacity,
  }) {
    final p0 = squareCenter(arrow.from, sqSize, orientation);
    final corner = squareCenter(elbowSquare, sqSize, orientation);
    final p2 = squareCenter(arrow.to, sqSize, orientation);

    final seg1 = corner - p0;
    final seg2 = p2 - corner;
    if (seg1.distance < 1 || seg2.distance < 1) return;

    final dir1 = seg1 / seg1.distance;
    final dir2 = seg2 / seg2.distance;
    final perp1 = Offset(-dir1.dy, dir1.dx);
    final perp2 = Offset(-dir2.dy, dir2.dx);

    final start = p0 + dir1 * (sqSize * 0.16);
    final tip = p2 - dir2 * (sqSize * 0.10);

    final headLength = sqSize * 0.36;
    final headHalfW = sqSize * 0.24;
    final halfW = sqSize * 0.095;
    final headBase = tip - dir2 * headLength;

    // Exact 90-degree rail intersection points for the +perp and -perp sides.
    final iPlus = corner + perp1 * halfW + perp2 * halfW;
    final iMinus = corner - perp1 * halfW - perp2 * halfW;

    final plusIsOuter = (perp2.dx * dir1.dx + perp2.dy * dir1.dy) > 0;
    final rawRPlus = plusIsOuter ? sqSize * 0.24 : sqSize * 0.08;
    final rawRMinus = plusIsOuter ? sqSize * 0.08 : sqSize * 0.24;

    final startPlus = start + perp1 * halfW;
    final startMinus = start - perp1 * halfW;
    final headPlus = headBase + perp2 * halfW;
    final headMinus = headBase - perp2 * halfW;

    final rPlus = math.min(
      rawRPlus,
      math.min((iPlus - startPlus).distance * 0.45, (headPlus - iPlus).distance * 0.45),
    );
    final rMinus = math.min(
      rawRMinus,
      math.min((iMinus - startMinus).distance * 0.45, (headMinus - iMinus).distance * 0.45),
    );

    final path = Path()
      ..moveTo(startPlus.dx, startPlus.dy)
      ..lineTo((iPlus - dir1 * rPlus).dx, (iPlus - dir1 * rPlus).dy)
      ..quadraticBezierTo(
        iPlus.dx,
        iPlus.dy,
        (iPlus + dir2 * rPlus).dx,
        (iPlus + dir2 * rPlus).dy,
      )
      ..lineTo(headPlus.dx, headPlus.dy)
      ..lineTo(
        headBase.dx + perp2.dx * headHalfW,
        headBase.dy + perp2.dy * headHalfW,
      )
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(
        headBase.dx - perp2.dx * headHalfW,
        headBase.dy - perp2.dy * headHalfW,
      )
      ..lineTo(headMinus.dx, headMinus.dy)
      ..lineTo((iMinus + dir2 * rMinus).dx, (iMinus + dir2 * rMinus).dy)
      ..quadraticBezierTo(
        iMinus.dx,
        iMinus.dy,
        (iMinus - dir1 * rMinus).dx,
        (iMinus - dir1 * rMinus).dy,
      )
      ..lineTo(startMinus.dx, startMinus.dy)
      ..close();

    _paintUnifiedArrowPath(canvas, path, arrow.color.color, opacity);
  }

  void _drawStraightArrow(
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
    final perp = Offset(-dir.dy, dir.dx);
    final shift = perp * lateralShift;

    final start = rawStart + dir * (sqSize * 0.16) + shift;
    final tip = rawEnd - dir * (sqSize * 0.10) + shift;

    final headLength = sqSize * 0.36;
    final headHalfWidth = sqSize * 0.24;
    final shaftHalfWidth = sqSize * 0.095;
    final shaftEnd = tip - dir * headLength;

    final path = Path()
      ..moveTo(start.dx + perp.dx * shaftHalfWidth,
          start.dy + perp.dy * shaftHalfWidth)
      ..lineTo(shaftEnd.dx + perp.dx * shaftHalfWidth,
          shaftEnd.dy + perp.dy * shaftHalfWidth)
      ..lineTo(shaftEnd.dx + perp.dx * headHalfWidth,
          shaftEnd.dy + perp.dy * headHalfWidth)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(shaftEnd.dx - perp.dx * headHalfWidth,
          shaftEnd.dy - perp.dy * headHalfWidth)
      ..lineTo(shaftEnd.dx - perp.dx * shaftHalfWidth,
          shaftEnd.dy - perp.dy * shaftHalfWidth)
      ..lineTo(start.dx - perp.dx * shaftHalfWidth,
          start.dy - perp.dy * shaftHalfWidth)
      ..close();

    _paintUnifiedArrowPath(canvas, path, arrow.color.color, opacity);
  }

  /// Paints the arrow fill followed by a crisp, solid, thin black perimeter border
  /// for maximum contrast on both light and dark squares.
  void _paintUnifiedArrowPath(
    Canvas canvas,
    Path path,
    Color arrowColor,
    double opacity,
  ) {
    final fillPaint = Paint()
      ..color = arrowColor.withValues(alpha: opacity)
      ..style = PaintingStyle.fill;

    final borderPaint = Paint()
      ..color = const Color(0xFF0A0A0A).withValues(alpha: opacity >= 0.85 ? 1.0 : 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.65
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(path, fillPaint);
    canvas.drawPath(path, borderPaint);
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
      ..color = const Color(0xE63A3F47)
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
      ..color = const Color(0xE63A3F47)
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
