import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';

import 'board_annotations.dart';

/// Two top-level sections displayed on the Training Practices page.
enum TrainingCategory {
  checkmates('Маты'),
  puzzles('Задачи');

  const TrainingCategory(this.label);

  final String label;
}

/// A built-in or user-saved chess position for teaching checkmates or puzzles.
@immutable
class TrainingPractice {
  const TrainingPractice({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.boardFen,
    required this.turn,
    this.isBuiltIn = false,
    this.annotations = const BoardAnnotations(),
  });

  final String id;
  final String title;
  final String description;
  final TrainingCategory category;
  final String boardFen;
  final Side turn;
  final bool isBuiltIn;
  final BoardAnnotations annotations;

  Board get board {
    try {
      return Board.parseFen(boardFen);
    } catch (_) {
      return Board.empty;
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'category': category.name,
        'boardFen': boardFen,
        'turn': turn.name,
        if (!annotations.isEmpty) 'annotations': annotations.toJson(),
      };

  static TrainingPractice? fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String?;
    final title = json['title'] as String?;
    final boardFen = json['boardFen'] as String?;
    if (id == null || title == null || boardFen == null) return null;

    final category = TrainingCategory.values.firstWhere(
      (c) => c.name == json['category'],
      orElse: () => TrainingCategory.puzzles,
    );
    final turn = json['turn'] == 'black' ? Side.black : Side.white;

    BoardAnnotations annotations = const BoardAnnotations();
    final rawAnn = json['annotations'];
    if (rawAnn is Map<String, dynamic>) {
      final rawArrows = rawAnn['arrows'];
      final arrows = <BoardArrow>[];
      if (rawArrows is List) {
        for (final item in rawArrows) {
          if (item is Map<String, dynamic>) {
            final parsed = BoardArrow.fromJson(item);
            if (parsed != null) arrows.add(parsed);
          }
        }
      }
      final rawMarks = rawAnn['marks'];
      final marks = <Square, SquareMark>{};
      if (rawMarks is Map) {
        for (final entry in rawMarks.entries) {
          final sq = Square.parse(entry.key.toString());
          if (sq != null && entry.value is Map<String, dynamic>) {
            final parsed = SquareMark.fromJson(entry.value as Map<String, dynamic>);
            if (!parsed.isEmpty) marks[sq] = parsed;
          }
        }
      }
      annotations = BoardAnnotations(
        arrows: List.unmodifiable(arrows),
        marks: Map.unmodifiable(marks),
      );
    }

    return TrainingPractice(
      id: id,
      title: title,
      description: json['description'] as String? ?? '',
      category: category,
      boardFen: boardFen,
      turn: turn,
      isBuiltIn: false,
      annotations: annotations,
    );
  }

  /// Curated built-in checkmates and beginner puzzles.
  static const List<TrainingPractice> builtInPractices = [
    // --- МАТЫ ---
    TrainingPractice(
      id: 'builtin_mate_ladder',
      title: 'Линейный мат двумя ладьями',
      description: 'Оттесните чёрного короля к краю доски двумя ладьями по очереди.',
      category: TrainingCategory.checkmates,
      boardFen: '4k3/8/8/8/8/8/R7/1R2K3',
      turn: Side.white,
      isBuiltIn: true,
    ),
    TrainingPractice(
      id: 'builtin_mate_queen',
      title: 'Мат ферзём и королём',
      description: 'Загоните короля на край доски и поставьте мат с поддержкой своего короля.',
      category: TrainingCategory.checkmates,
      boardFen: '4k3/8/8/8/8/4K3/3Q4/8',
      turn: Side.white,
      isBuiltIn: true,
    ),
    TrainingPractice(
      id: 'builtin_mate_rook',
      title: 'Мат одной ладьёй',
      description: 'Классический эндшпиль: поставьте королей в оппозицию и дайте мат ладьёй.',
      category: TrainingCategory.checkmates,
      boardFen: '3k4/8/3K4/8/8/8/8/R7',
      turn: Side.white,
      isBuiltIn: true,
    ),
    TrainingPractice(
      id: 'builtin_mate_scholar',
      title: 'Детский мат (в 1 ход)',
      description: 'Найдите удар ферзём по слабому пункту f7 при поддержке слона.',
      category: TrainingCategory.checkmates,
      boardFen: 'r1bqkbnr/pppp1ppp/2n5/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR',
      turn: Side.white,
      isBuiltIn: true,
    ),
    TrainingPractice(
      id: 'builtin_mate_backrank',
      title: 'Мат по последней горизонтали',
      description: 'Свои же пешки заперли чёрного короля — поставьте мат ладьёй в 1 ход.',
      category: TrainingCategory.checkmates,
      boardFen: '6k1/5ppp/8/8/8/8/5PPP/3R2K1',
      turn: Side.white,
      isBuiltIn: true,
    ),
    TrainingPractice(
      id: 'builtin_mate_smothered',
      title: 'Спёртый мат конём',
      description: 'Конь перепрыгивает фигуры и ставит мат запертому королю.',
      category: TrainingCategory.checkmates,
      boardFen: '6rk/6pp/7N/8/8/8/8/6K1',
      turn: Side.white,
      isBuiltIn: true,
    ),

    // --- ЗАДАЧИ ---
    TrainingPractice(
      id: 'builtin_puzzle_knight_drill',
      title: 'Тренировка хода коня',
      description: 'Пустая доска с одним конём: изучаем прыжки буквой «Г».',
      category: TrainingCategory.puzzles,
      boardFen: '8/8/8/3N4/8/8/8/8',
      turn: Side.white,
      isBuiltIn: true,
    ),
    TrainingPractice(
      id: 'builtin_puzzle_royal_fork',
      title: 'Королевская вилка конём',
      description: 'Нападите конём одновременно на чёрного короля и ферзя.',
      category: TrainingCategory.puzzles,
      boardFen: '4k3/3q4/8/8/4N3/8/8/4K3',
      turn: Side.white,
      isBuiltIn: true,
    ),
    TrainingPractice(
      id: 'builtin_puzzle_pin',
      title: 'Связка слоном',
      description: 'Свяжите чёрного ферзя с королём одним ходом слона.',
      category: TrainingCategory.puzzles,
      boardFen: '4k3/3q4/8/8/8/8/4B3/4K3',
      turn: Side.white,
      isBuiltIn: true,
    ),
    TrainingPractice(
      id: 'builtin_puzzle_skewer',
      title: 'Сквозной удар ладьёй',
      description: 'Дайте шах королю на 8-й линии, чтобы забрать ферзя позади него.',
      category: TrainingCategory.puzzles,
      boardFen: '2k3q1/8/8/8/8/8/8/R3K3',
      turn: Side.white,
      isBuiltIn: true,
    ),
    TrainingPractice(
      id: 'builtin_puzzle_double_attack',
      title: 'Двойной удар ферзём',
      description: 'Найдите ход ферзём с шахом и одновременным нападением на ладью.',
      category: TrainingCategory.puzzles,
      boardFen: '4k3/8/8/7r/3Q4/8/8/4K3',
      turn: Side.white,
      isBuiltIn: true,
    ),
    TrainingPractice(
      id: 'builtin_puzzle_promotion',
      title: 'Превращение пешки',
      description: 'Проведите белую пешку на последнюю горизонталь и выберите фигуру.',
      category: TrainingCategory.puzzles,
      boardFen: '8/4P3/8/8/8/8/8/4K2k',
      turn: Side.white,
      isBuiltIn: true,
    ),
  ];
}
