import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';

/// A single immutable snapshot in the move/position history.
@immutable
class SessionSnapshot {
  const SessionSnapshot({
    required this.board,
    required this.turn,
    this.position,
    this.lastMoveFrom,
    this.lastMoveTo,
    this.moveLabel,
  });

  /// Current piece placement on the 8x8 board (always valid, even without kings).
  final Board board;

  /// Active side to move.
  final Side turn;

  /// Full chess [Position] when the board is a valid chess position (both kings present).
  /// `null` when practicing with an incomplete board (e.g. single knight drill).
  final Position? position;

  /// Last move squares for highlighting.
  final Square? lastMoveFrom;
  final Square? lastMoveTo;

  /// Human-readable move label (SAN like `Nf3` or coordinate move like `b1-c3`).
  final String? moveLabel;

  bool get hasFullRules => position != null;

  bool get isCheck => position?.isCheck ?? false;
  bool get isCheckmate => position?.isCheckmate ?? false;
  bool get isStalemate => position?.isStalemate ?? false;
  bool get isInsufficientMaterial => position?.isInsufficientMaterial ?? false;

  /// FEN representation usable for network sync with the student web client.
  String get fen {
    if (position != null) return position!.fen;
    return Setup(
      board: board,
      turn: turn,
      castlingRights: SquareSet.empty,
      halfmoves: 0,
      fullmoves: 1,
    ).fen;
  }

  Map<String, dynamic> toJson() => {
        'fen': fen,
        'boardFen': board.fen,
        'turn': turn.name,
        'hasFullRules': hasFullRules,
        'isCheck': isCheck,
        'isCheckmate': isCheckmate,
        'isStalemate': isStalemate,
        if (lastMoveFrom != null) 'lastFrom': lastMoveFrom!.name,
        if (lastMoveTo != null) 'lastTo': lastMoveTo!.name,
        if (moveLabel != null) 'label': moveLabel,
      };
}
