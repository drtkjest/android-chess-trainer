import 'package:dartchess/dartchess.dart';

import '../models/session_snapshot.dart';

/// Result of attempting to play a move on a [SessionSnapshot].
class MoveExecutionResult {
  const MoveExecutionResult({
    required this.snapshot,
    this.needsPromotion = false,
  });

  final SessionSnapshot? snapshot;
  final bool needsPromotion;
}

/// Encapsulates all chess rule validation.
///
/// - When both kings are present and the setup is a legal chess position,
///   delegates completely to `dartchess` [Chess] (full rules: castling,
///   en passant, pins, checks, checkmate, stalemate, SAN notation).
/// - When practicing without one or both kings (e.g. a lone knight drill),
///   computes piece movement rules directly using `dartchess` bitboard attacks
///   so beginners can practice individual piece movement on an empty board.
class ChessRulesService {
  const ChessRulesService();

  /// Creates the standard initial match snapshot.
  SessionSnapshot createInitialMatch() {
    const pos = Chess.initial;
    return SessionSnapshot(
      board: pos.board,
      turn: pos.turn,
      position: pos,
    );
  }

  /// Creates an empty practice board snapshot.
  SessionSnapshot createEmptyPractice({Side turn = Side.white}) {
    return SessionSnapshot(
      board: Board.empty,
      turn: turn,
      position: null,
    );
  }

  /// Builds a snapshot from an arbitrary [board] and [turn], automatically
  /// upgrading to full `dartchess` rules whenever the position is legal.
  SessionSnapshot buildSnapshotFromBoard(
    Board board,
    Side turn, {
    Square? lastMoveFrom,
    Square? lastMoveTo,
    String? moveLabel,
  }) {
    Position? validPos;
    try {
      final setup = Setup(
        board: board,
        turn: turn,
        castlingRights: _inferCastlingRights(board),
        halfmoves: 0,
        fullmoves: 1,
      );
      validPos = Chess.fromSetup(setup, ignoreImpossibleCheck: true);
    } on PositionSetupException {
      // Missing king(s) or pawn on back rank — fall back to piece-drill mode.
      validPos = null;
    }

    return SessionSnapshot(
      board: board,
      turn: turn,
      position: validPos,
      lastMoveFrom: lastMoveFrom,
      lastMoveTo: lastMoveTo,
      moveLabel: moveLabel,
    );
  }

  /// Returns all destination squares reachable from [from] in [snapshot].
  Set<Square> legalDestinationsFor(SessionSnapshot snapshot, Square from) {
    final piece = snapshot.board.pieceAt(from);
    if (piece == null) return const {};

    if (snapshot.position != null) {
      if (piece.color != snapshot.turn) return const {};
      final legal = makeLegalMoves(snapshot.position!);
      return legal[from] ?? const {};
    }

    // Piece-drill mode (no kings or custom training setup):
    // Allow moving pieces of the current turn (or any piece if only one side is on the board).
    final hasCurrentSidePieces = snapshot.board.bySide(snapshot.turn).isNotEmpty;
    if (hasCurrentSidePieces && piece.color != snapshot.turn) {
      return const {};
    }

    return _drillDestinations(snapshot.board, from, piece);
  }

  /// Checks whether moving from [from] to [to] requires choosing a promotion piece.
  bool isPromotionMove(SessionSnapshot snapshot, Square from, Square to) {
    final piece = snapshot.board.pieceAt(from);
    if (piece == null || piece.role != Role.pawn) return false;
    final dests = legalDestinationsFor(snapshot, from);
    if (!dests.contains(to)) return false;
    return (piece.color == Side.white && to.rank == Rank.eighth) ||
        (piece.color == Side.black && to.rank == Rank.first);
  }

  /// Executes a move from [from] to [to], returning the next [SessionSnapshot]
  /// or `null` if the move is illegal.
  SessionSnapshot? makeMove(
    SessionSnapshot snapshot,
    Square from,
    Square to, {
    Role? promotion,
  }) {
    final piece = snapshot.board.pieceAt(from);
    if (piece == null) return null;

    if (snapshot.position != null) {
      final pos = snapshot.position!;
      final move = NormalMove(from: from, to: to, promotion: promotion);
      if (!pos.isLegal(move)) return null;

      final (nextPos, san) = pos.makeSan(move);
      return SessionSnapshot(
        board: nextPos.board,
        turn: nextPos.turn,
        position: nextPos,
        lastMoveFrom: from,
        lastMoveTo: to,
        moveLabel: san,
      );
    }

    // Piece-drill mode (kingless or incomplete practice setup).
    final dests = legalDestinationsFor(snapshot, from);
    if (!dests.contains(to)) return null;

    final movedPiece = (piece.role == Role.pawn && promotion != null)
        ? Piece(color: piece.color, role: promotion, promoted: true)
        : piece;

    final nextBoard = snapshot.board.removePieceAt(from).setPieceAt(to, movedPiece);

    // If only one color exists on the board, keep that color's turn so the student
    // can repeatedly practice moving e.g. a lone knight across the board!
    final opponentHasPieces = nextBoard.bySide(piece.color.opposite).isNotEmpty;
    final nextTurn = opponentHasPieces ? piece.color.opposite : piece.color;

    final captured = snapshot.board.pieceAt(to) != null;
    final sep = captured ? 'x' : '-';
    final label = '${from.name}$sep${to.name}';

    return buildSnapshotFromBoard(
      nextBoard,
      nextTurn,
      lastMoveFrom: from,
      lastMoveTo: to,
      moveLabel: label,
    );
  }

  /// Computes standard movement squares for a piece when full chess rules
  /// cannot be initialized (e.g. missing kings on a practice board).
  Set<Square> _drillDestinations(Board board, Square from, Piece piece) {
    final ownPieces = board.bySide(piece.color);
    final enemyPieces = board.bySide(piece.color.opposite);

    SquareSet targets = switch (piece.role) {
      Role.knight => knightAttacks(from).diff(ownPieces),
      Role.bishop => bishopAttacks(from, board.occupied).diff(ownPieces),
      Role.rook => rookAttacks(from, board.occupied).diff(ownPieces),
      Role.queen => queenAttacks(from, board.occupied).diff(ownPieces),
      Role.king => kingAttacks(from).diff(ownPieces),
      Role.pawn => _pawnDrillTargets(board, from, piece.color, enemyPieces),
    };

    return targets.squares.toSet();
  }

  SquareSet _pawnDrillTargets(
    Board board,
    Square from,
    Side side,
    SquareSet enemyPieces,
  ) {
    var result = SquareSet.empty;
    final dir = side == Side.white ? 1 : -1;
    final nextRankIndex = from.rank.value + dir;
    if (nextRankIndex >= 0 && nextRankIndex <= 7) {
      final oneStep = Square.fromCoords(from.file, Rank(nextRankIndex));
      if (!board.occupied.has(oneStep)) {
        result = result.withSquare(oneStep);
        final isStartRank =
            (side == Side.white && from.rank == Rank.second) ||
            (side == Side.black && from.rank == Rank.seventh);
        if (isStartRank) {
          final twoStep = Square.fromCoords(from.file, Rank(from.rank.value + dir * 2));
          if (!board.occupied.has(twoStep)) {
            result = result.withSquare(twoStep);
          }
        }
      }
    }
    // Diagonal captures.
    result = result.union(pawnAttacks(side, from).intersect(enemyPieces));
    return result;
  }

  /// Infers reasonable castling rights for a custom-edited position
  /// if king and rooks stand on their home squares.
  SquareSet _inferCastlingRights(Board board) {
    var rights = SquareSet.empty;
    if (board.pieceAt(Square.e1) == Piece.whiteKing) {
      if (board.pieceAt(Square.a1) == Piece.whiteRook) {
        rights = rights.withSquare(Square.a1);
      }
      if (board.pieceAt(Square.h1) == Piece.whiteRook) {
        rights = rights.withSquare(Square.h1);
      }
    }
    if (board.pieceAt(Square.e8) == Piece.blackKing) {
      if (board.pieceAt(Square.a8) == Piece.blackRook) {
        rights = rights.withSquare(Square.a8);
      }
      if (board.pieceAt(Square.h8) == Piece.blackRook) {
        rights = rights.withSquare(Square.h8);
      }
    }
    return rights;
  }
}
