import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import 'trainer_mode.dart';

/// Named arrow colors available in the palette.
enum ArrowColor {
  green(Color(0xFF2E9E5B), 'Зелёный'),
  orange(Color(0xFFE67E22), 'Оранжевый'),
  blue(Color(0xFF2D8CFF), 'Синий'),
  red(Color(0xFFE53935), 'Красный'),
  purple(Color(0xFF8E44AD), 'Фиолетовый');

  const ArrowColor(this.color, this.label);

  final Color color;
  final String label;
}

/// A directional arrow drawn between two distinct squares.
///
/// For knight moves (1×2 or 2×1), [via] stores the orthogonal corner square
/// so the arrow renders as a clean L-shape following the trainer's drag path.
@immutable
class BoardArrow {
  const BoardArrow({
    required this.from,
    required this.to,
    required this.color,
    this.author = AnnotationAuthor.trainer,
    this.via,
  });

  final Square from;
  final Square to;
  final ArrowColor color;
  final AnnotationAuthor author;

  /// Optional elbow square for L-shaped knight arrows.
  final Square? via;

  bool get isKnightJump {
    final df = (to.file.value - from.file.value).abs();
    final dr = (to.rank.value - from.rank.value).abs();
    return (df == 1 && dr == 2) || (df == 2 && dr == 1);
  }

  /// Resolves the elbow square for an L-shaped knight arrow (uses [via] if set,
  /// otherwise defaults to the longer leg first).
  Square? get resolvedElbow {
    if (!isKnightJump) return via;
    if (via != null) return via;
    final df = (to.file.value - from.file.value).abs();
    final dr = (to.rank.value - from.rank.value).abs();
    if (dr > df) {
      return Square.fromCoords(from.file, to.rank);
    }
    return Square.fromCoords(to.file, from.rank);
  }

  bool sameVector(BoardArrow other) => from == other.from && to == other.to;

  bool isOppositeOf(BoardArrow other) => from == other.to && to == other.from;

  Map<String, dynamic> toJson() => {
        'from': from.name,
        'to': to.name,
        'color': color.name,
        'author': author.name,
        if (via != null) 'via': via!.name,
      };

  static BoardArrow? fromJson(Map<String, dynamic> json) {
    final from = Square.parse(json['from'] as String? ?? '');
    final to = Square.parse(json['to'] as String? ?? '');
    if (from == null || to == null || from == to) return null;
    final color = ArrowColor.values.firstWhere(
      (c) => c.name == json['color'],
      orElse: () => ArrowColor.green,
    );
    final author = AnnotationAuthor.values.firstWhere(
      (a) => a.name == json['author'],
      orElse: () => AnnotationAuthor.trainer,
    );
    final via = Square.parse(json['via'] as String? ?? '');
    return BoardArrow(
      from: from,
      to: to,
      color: color,
      author: author,
      via: via,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BoardArrow &&
          other.from == from &&
          other.to == to &&
          other.color == color &&
          other.author == author &&
          other.via == via;

  @override
  int get hashCode => Object.hash(from, to, color, author, via);
}

/// Types of square marks available to the trainer.
enum SquareMarkType {
  /// Dark-gray X cross.
  cross('Крестик'),

  /// Circle / O symbol.
  circle('Нолик'),

  /// Translucent mint-green square highlight.
  greenFill('Зелёная'),

  /// Translucent red square highlight.
  redFill('Красная'),

  /// Translucent blue square highlight.
  blueFill('Синяя'),

  /// Translucent purple square highlight.
  purpleFill('Фиолетовая');

  const SquareMarkType(this.label);

  final String label;

  bool get isFill =>
      this == greenFill ||
      this == redFill ||
      this == blueFill ||
      this == purpleFill;
  bool get isSymbol => this == cross || this == circle;
}

/// Combined mark state on a single square.
/// Allows combining a translucent color fill with a symbol (e.g. red fill + X).
@immutable
class SquareMark {
  const SquareMark({
    this.fill,
    this.symbol,
  });

  final SquareMarkType? fill;
  final SquareMarkType? symbol;

  bool get isEmpty => fill == null && symbol == null;

  SquareMark toggle(SquareMarkType type) {
    if (type.isFill) {
      return SquareMark(
        fill: fill == type ? null : type,
        symbol: symbol,
      );
    } else {
      return SquareMark(
        fill: fill,
        symbol: symbol == type ? null : type,
      );
    }
  }

  Map<String, dynamic> toJson() => {
        if (fill != null) 'fill': fill!.name,
        if (symbol != null) 'symbol': symbol!.name,
      };

  static SquareMark fromJson(Map<String, dynamic> json) {
    SquareMarkType? parseType(String? name) {
      if (name == null) return null;
      for (final t in SquareMarkType.values) {
        if (t.name == name) return t;
      }
      return null;
    }

    return SquareMark(
      fill: parseType(json['fill'] as String?),
      symbol: parseType(json['symbol'] as String?),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SquareMark && other.fill == fill && other.symbol == symbol;

  @override
  int get hashCode => Object.hash(fill, symbol);
}

/// Immutable container for all arrows and square marks on the board.
@immutable
class BoardAnnotations {
  const BoardAnnotations({
    this.arrows = const [],
    this.marks = const {},
  });

  final List<BoardArrow> arrows;
  final Map<Square, SquareMark> marks;

  bool get isEmpty => arrows.isEmpty && marks.isEmpty;

  /// Adds, recolors, or removes an arrow while preventing overlapping duplicates
  /// on the exact same (from, to) vector.
  BoardAnnotations toggleArrow(BoardArrow arrow) {
    if (arrow.from == arrow.to) return this;

    final nextArrows = List<BoardArrow>.from(arrows);
    final existingIdx = nextArrows.indexWhere((a) => a.sameVector(arrow));

    if (existingIdx != -1) {
      final existing = nextArrows[existingIdx];
      if (existing.color == arrow.color &&
          existing.author == arrow.author &&
          existing.resolvedElbow == arrow.resolvedElbow) {
        // Drawing the exact same arrow removes it.
        nextArrows.removeAt(existingIdx);
      } else {
        // Different color, author, or L-bend replaces the arrow on this vector so they never stack.
        nextArrows[existingIdx] = arrow;
      }
    } else {
      nextArrows.add(arrow);
    }

    return BoardAnnotations(arrows: List.unmodifiable(nextArrows), marks: marks);
  }

  /// Toggles a mark (fill or symbol) on [square].
  BoardAnnotations toggleMark(Square square, SquareMarkType type) {
    final nextMarks = Map<Square, SquareMark>.from(marks);
    final current = nextMarks[square] ?? const SquareMark();
    final updated = current.toggle(type);
    if (updated.isEmpty) {
      nextMarks.remove(square);
    } else {
      nextMarks[square] = updated;
    }
    return BoardAnnotations(arrows: arrows, marks: Map.unmodifiable(nextMarks));
  }

  BoardAnnotations clearAll() => const BoardAnnotations();

  BoardAnnotations clearByAuthor(AnnotationAuthor author) {
    final remaining = arrows.where((a) => a.author != author).toList();
    return BoardAnnotations(
      arrows: List.unmodifiable(remaining),
      marks: author == AnnotationAuthor.trainer ? const {} : marks,
    );
  }

  Map<String, dynamic> toJson() => {
        'arrows': arrows.map((a) => a.toJson()).toList(),
        'marks': {
          for (final entry in marks.entries) entry.key.name: entry.value.toJson(),
        },
      };
}
