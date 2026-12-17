import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';

import '../../../../domain/models/board_annotations.dart';
import '../../../../domain/models/piece_pack.dart';
import '../../../../domain/models/session_snapshot.dart';
import '../../../../domain/models/trainer_mode.dart';
import '../../../../domain/services/chess_rules_service.dart';

/// Result of attempting a move from UI interaction.
enum MoveAttemptOutcome {
  moved,
  needsPromotion,
  blockedByHistoryView,
  illegal,
}

/// Manages all state for the Chess Trainer screen (Match & Practice modes,
/// replay history vs real undo, non-overlapping arrows, marks, and editor).
class TrainerViewModel extends ChangeNotifier {
  TrainerViewModel({
    ChessRulesService rulesService = const ChessRulesService(),
    SessionMode initialMode = SessionMode.match,
  })  : _rules = rulesService,
        _sessionMode = initialMode {
    _initSession(initialMode, notify: false);
  }

  final ChessRulesService _rules;

  SessionMode _sessionMode;
  ToolMode _toolMode = ToolMode.move;
  Side _boardOrientation = Side.white;
  bool _showLegalMoveHints = true;
  bool _studentArrowsEnabled = true;

  List<SessionSnapshot> _history = [];
  int _viewIndex = 0;

  BoardAnnotations _annotations = const BoardAnnotations();
  ArrowColor _activeArrowColor = ArrowColor.green;
  SquareMarkType _activeMarkType = SquareMarkType.cross;

  Square? _selectedSquare;
  Piece? _selectedEditorPiece = Piece.whiteQueen;

  PiecePack _piecePack = PiecePack.classic;

  // --- Getters ---

  SessionMode get sessionMode => _sessionMode;
  ToolMode get toolMode => _toolMode;
  Side get boardOrientation => _boardOrientation;
  bool get showLegalMoveHints => _showLegalMoveHints;
  bool get studentArrowsEnabled => _studentArrowsEnabled;

  List<SessionSnapshot> get history => List.unmodifiable(_history);
  int get viewIndex => _viewIndex;
  int get totalSteps => _history.length;
  bool get isViewingHistory => _viewIndex < _history.length - 1;
  bool get canStepBack => _viewIndex > 0;
  bool get canStepForward => _viewIndex < _history.length - 1;
  bool get canUndo => _history.length > 1;

  SessionSnapshot get currentSnapshot => _history[_viewIndex];
  SessionSnapshot get latestSnapshot => _history.last;

  BoardAnnotations get annotations => _annotations;
  ArrowColor get activeArrowColor => _activeArrowColor;
  SquareMarkType get activeMarkType => _activeMarkType;

  Square? get selectedSquare => _selectedSquare;
  Piece? get selectedEditorPiece => _selectedEditorPiece;
  PiecePack get piecePack => _piecePack;

  Set<Square> get legalDestinations {
    if (_selectedSquare == null ||
        _toolMode != ToolMode.move ||
        isViewingHistory) {
      return const {};
    }
    return _rules.legalDestinationsFor(currentSnapshot, _selectedSquare!);
  }

  // --- Mode switching ---

  void switchSessionMode(SessionMode mode) {
    if (_sessionMode == mode) return;
    _initSession(mode, notify: true);
  }

  void restartCurrentSession() {
    _initSession(_sessionMode, notify: true);
  }

  void _initSession(SessionMode mode, {required bool notify}) {
    _sessionMode = mode;
    _selectedSquare = null;
    _annotations = const BoardAnnotations();

    if (mode == SessionMode.match) {
      _history = [_rules.createInitialMatch()];
      _toolMode = ToolMode.move;
    } else {
      // Practice starts with an empty board and the piece editor ready!
      _history = [_rules.createEmptyPractice(turn: Side.white)];
      _toolMode = ToolMode.edit;
      _selectedEditorPiece = Piece.whiteQueen;
    }
    _viewIndex = 0;

    if (notify) notifyListeners();
  }

  void setToolMode(ToolMode mode) {
    // Editor is only available in Practice mode.
    if (mode == ToolMode.edit && _sessionMode != SessionMode.practice) {
      return;
    }
    if (_toolMode == mode) return;
    _toolMode = mode;
    _selectedSquare = null;
    notifyListeners();
  }

  void flipBoard() {
    _boardOrientation = _boardOrientation.opposite;
    notifyListeners();
  }

  void toggleLegalMoveHints() {
    _showLegalMoveHints = !_showLegalMoveHints;
    notifyListeners();
  }

  void toggleStudentArrowsEnabled() {
    _studentArrowsEnabled = !_studentArrowsEnabled;
    notifyListeners();
  }

  void setPiecePack(PiecePack pack) {
    if (_piecePack.id == pack.id) return;
    _piecePack = pack;
    notifyListeners();
  }

  // --- Moving pieces ---

  /// Handles tapping a square while in [ToolMode.move].
  /// Returns `(outcome, from, to)` if a move was attempted so UI can show
  /// a promotion dialog when [MoveAttemptOutcome.needsPromotion] is returned.
  (MoveAttemptOutcome, Square?, Square?) tapSquareForMove(Square square) {
    if (isViewingHistory) {
      return (MoveAttemptOutcome.blockedByHistoryView, null, null);
    }

    final snapshot = currentSnapshot;
    final tappedPiece = snapshot.board.pieceAt(square);

    if (_selectedSquare == null) {
      if (tappedPiece != null &&
          _rules.legalDestinationsFor(snapshot, square).isNotEmpty) {
        _selectedSquare = square;
        notifyListeners();
      }
      return (MoveAttemptOutcome.illegal, null, null);
    }

    // Tapping the same square deselects it.
    if (_selectedSquare == square) {
      _selectedSquare = null;
      notifyListeners();
      return (MoveAttemptOutcome.illegal, null, null);
    }

    final from = _selectedSquare!;
    final dests = _rules.legalDestinationsFor(snapshot, from);

    if (dests.contains(square)) {
      if (_rules.isPromotionMove(snapshot, from, square)) {
        return (MoveAttemptOutcome.needsPromotion, from, square);
      }
      final outcome = tryMove(from, square);
      return (outcome, from, square);
    }

    // Tapping another movable piece switches selection smoothly.
    if (tappedPiece != null &&
        _rules.legalDestinationsFor(snapshot, square).isNotEmpty) {
      _selectedSquare = square;
      notifyListeners();
      return (MoveAttemptOutcome.illegal, null, null);
    }

    _selectedSquare = null;
    notifyListeners();
    return (MoveAttemptOutcome.illegal, null, null);
  }

  /// Attempts to move from [from] to [to] (used by both drag-and-drop and tap).
  MoveAttemptOutcome tryMove(Square from, Square to, {Role? promotion}) {
    if (isViewingHistory) {
      return MoveAttemptOutcome.blockedByHistoryView;
    }
    final snapshot = currentSnapshot;

    if (promotion == null && _rules.isPromotionMove(snapshot, from, to)) {
      return MoveAttemptOutcome.needsPromotion;
    }

    final next = _rules.makeMove(snapshot, from, to, promotion: promotion);
    if (next == null) {
      return MoveAttemptOutcome.illegal;
    }

    _history = [..._history, next];
    _viewIndex = _history.length - 1;
    _selectedSquare = null;
    // Clear previous move's arrows/marks cleanly when a new move is played.
    _annotations = const BoardAnnotations();
    notifyListeners();
    return MoveAttemptOutcome.moved;
  }

  // --- History: Replay (picture only) vs Real Undo ---

  void goToFirst() {
    if (_viewIndex == 0) return;
    _viewIndex = 0;
    _selectedSquare = null;
    notifyListeners();
  }

  void stepBack() {
    if (!canStepBack) return;
    _viewIndex--;
    _selectedSquare = null;
    notifyListeners();
  }

  void stepForward() {
    if (!canStepForward) return;
    _viewIndex++;
    _selectedSquare = null;
    notifyListeners();
  }

  void goToLatest() {
    if (!isViewingHistory) return;
    _viewIndex = _history.length - 1;
    _selectedSquare = null;
    notifyListeners();
  }

  void jumpToIndex(int index) {
    final clamped = index.clamp(0, _history.length - 1);
    if (clamped == _viewIndex) return;
    _viewIndex = clamped;
    _selectedSquare = null;
    notifyListeners();
  }

  /// Completely removes the last move from history (takeback so player can re-move).
  void undoLastMove() {
    if (!canUndo) return;
    _history = _history.sublist(0, _history.length - 1);
    _viewIndex = _history.length - 1;
    _selectedSquare = null;
    _annotations = const BoardAnnotations();
    notifyListeners();
  }

  /// Truncates all moves after [viewIndex], letting the game continue from
  /// the currently inspected historical position.
  void continueFromViewedPosition() {
    if (!isViewingHistory) return;
    _history = _history.sublist(0, _viewIndex + 1);
    _selectedSquare = null;
    _annotations = const BoardAnnotations();
    notifyListeners();
  }

  // --- Arrows & Marks ---

  void setActiveArrowColor(ArrowColor color) {
    _activeArrowColor = color;
    _toolMode = ToolMode.arrow;
    _selectedSquare = null;
    notifyListeners();
  }

  void setActiveMarkType(SquareMarkType type) {
    _activeMarkType = type;
    _toolMode = ToolMode.mark;
    _selectedSquare = null;
    notifyListeners();
  }

  void toggleArrow(
    Square from,
    Square to, {
    AnnotationAuthor author = AnnotationAuthor.trainer,
    ArrowColor? colorOverride,
    Square? via,
  }) {
    if (author == AnnotationAuthor.student && !_studentArrowsEnabled) return;
    if (from == to) return;

    final arrow = BoardArrow(
      from: from,
      to: to,
      color: colorOverride ?? _activeArrowColor,
      author: author,
      via: via,
    );
    _annotations = _annotations.toggleArrow(arrow);
    notifyListeners();
  }

  void toggleMark(Square square) {
    _annotations = _annotations.toggleMark(square, _activeMarkType);
    notifyListeners();
  }

  void clearAllAnnotations() {
    if (_annotations.isEmpty) return;
    _annotations = _annotations.clearAll();
    notifyListeners();
  }

  void clearStudentArrows() {
    _annotations = _annotations.clearByAuthor(AnnotationAuthor.student);
    notifyListeners();
  }

  // --- Practice Board Editor ---

  void selectEditorPiece(Piece? piece) {
    _selectedEditorPiece = piece;
    if (_sessionMode == SessionMode.practice) {
      _toolMode = ToolMode.edit;
    }
    _selectedSquare = null;
    notifyListeners();
  }

  /// Places or toggles [selectedEditorPiece] (or erases if `null`) at [square].
  void applyEditorTap(Square square) {
    if (_sessionMode != SessionMode.practice) return;
    final board = currentSnapshot.board;

    final Board nextBoard;
    if (_selectedEditorPiece == null) {
      nextBoard = board.removePieceAt(square);
    } else if (board.pieceAt(square) == _selectedEditorPiece) {
      nextBoard = board.removePieceAt(square);
    } else {
      nextBoard = board.setPieceAt(square, _selectedEditorPiece!);
    }

    _replacePracticePosition(nextBoard, currentSnapshot.turn);
  }

  /// Moves a piece freely to another square during Practice editing.
  void movePieceFreely(Square from, Square? to) {
    if (_sessionMode != SessionMode.practice) return;
    final board = currentSnapshot.board;
    final piece = board.pieceAt(from);
    if (piece == null) return;

    var nextBoard = board.removePieceAt(from);
    if (to != null) {
      nextBoard = nextBoard.setPieceAt(to, piece);
    }
    _replacePracticePosition(nextBoard, currentSnapshot.turn);
  }

  /// Switches active side to move (Белые / Чёрные) in Practice mode.
  void setPracticeTurn(Side side) {
    if (_sessionMode != SessionMode.practice) return;
    if (currentSnapshot.turn == side) return;
    _replacePracticePosition(currentSnapshot.board, side);
  }

  /// Clears all pieces on the Practice board.
  void clearPracticeBoard() {
    if (_sessionMode != SessionMode.practice) return;
    _replacePracticePosition(Board.empty, Side.white);
    _annotations = const BoardAnnotations();
    notifyListeners();
  }

  /// Fills the Practice board with the standard 32 starting pieces.
  void fillStandardPracticeBoard() {
    if (_sessionMode != SessionMode.practice) return;
    _replacePracticePosition(Board.standard, Side.white);
  }

  void _replacePracticePosition(Board nextBoard, Side turn) {
    final snapshot = _rules.buildSnapshotFromBoard(nextBoard, turn);
    _history = [snapshot];
    _viewIndex = 0;
    _selectedSquare = null;
    notifyListeners();
  }

  // --- Network sync snapshot (ready for Stage 3 LAN WebSocket server) ---

  Map<String, dynamic> toSyncPayload() => {
        'mode': _sessionMode.name,
        'snapshot': currentSnapshot.toJson(),
        'viewIndex': _viewIndex,
        'totalSteps': _history.length,
        'isViewingHistory': isViewingHistory,
        'annotations': _annotations.toJson(),
        'studentArrowsEnabled': _studentArrowsEnabled,
      };
}
