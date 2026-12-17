import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;

import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';

import '../../../../domain/models/board_annotations.dart';
import '../../../../domain/models/piece_pack.dart';
import '../../../../domain/models/session_snapshot.dart';
import '../../../../domain/models/trainer_mode.dart';

enum StudentConnectionState {
  connecting,
  connected,
  reconnecting,
  disconnected,
}

/// Manages the native Android Student WebSocket connection and local UI state
/// (selection, board orientation, active arrow color, and outgoing moves/arrows).
class StudentViewModel extends ChangeNotifier {
  StudentViewModel({required String hostAddress})
      : _normalizedBase = _normalizeBaseUrl(hostAddress);

  final String _normalizedBase;

  io.WebSocket? _socket;
  Timer? _reconnectTimer;
  bool _disposed = false;

  StudentConnectionState _connectionState = StudentConnectionState.connecting;
  String? _errorMessage;

  SessionMode _sessionMode = SessionMode.match;
  StudentSide _studentSide = StudentSide.black;
  Side _orientation = Side.black;
  bool _userFlippedManually = false;
  StudentSide? _lastAutoSide;

  SessionSnapshot _snapshot = const SessionSnapshot(
    board: Board.empty,
    turn: Side.white,
  );
  Square? _checkedKingSquare;
  bool _isCheck = false;
  bool _isCheckmate = false;
  bool _isStalemate = false;

  Map<Square, Set<Square>> _legalMoves = const {};
  bool _showLegalMoveHints = true;
  int _viewIndex = 0;
  int _totalSteps = 1;
  bool _isViewingHistory = false;

  BoardAnnotations _annotations = const BoardAnnotations();
  bool _studentArrowsEnabled = true;

  ToolMode _toolMode = ToolMode.move;
  ArrowColor _activeArrowColor = ArrowColor.blue;
  Square? _selectedSquare;

  PiecePack _piecePack = PiecePack.classic;

  // --- Getters ---

  String get hostBaseUrl => _normalizedBase;
  StudentConnectionState get connectionState => _connectionState;
  String? get errorMessage => _errorMessage;

  SessionMode get sessionMode => _sessionMode;
  StudentSide get studentSide => _studentSide;
  Side get orientation => _orientation;

  SessionSnapshot get snapshot => _snapshot;
  Square? get checkedKingSquare => _checkedKingSquare;
  bool get isCheck => _isCheck;
  bool get isCheckmate => _isCheckmate;
  bool get isStalemate => _isStalemate;

  bool get showLegalMoveHints => _showLegalMoveHints;
  int get viewIndex => _viewIndex;
  int get totalSteps => _totalSteps;
  bool get isViewingHistory => _isViewingHistory;

  BoardAnnotations get annotations => _annotations;
  bool get studentArrowsEnabled => _studentArrowsEnabled;
  bool get hasStudentArrows =>
      _annotations.arrows.any((a) => a.author == AnnotationAuthor.student);

  ToolMode get toolMode => _toolMode;
  ArrowColor get activeArrowColor => _activeArrowColor;
  Square? get selectedSquare => _selectedSquare;
  PiecePack get piecePack => _piecePack;

  Set<Square> get legalDestinations {
    if (_selectedSquare == null ||
        _toolMode != ToolMode.move ||
        _isViewingHistory) {
      return const {};
    }
    return _legalMovesFor(_selectedSquare!);
  }

  static String _normalizeBaseUrl(String raw) {
    var trimmed = raw.trim();
    if (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      trimmed = 'http://$trimmed';
    }
    return trimmed;
  }

  String get _wsUrl {
    if (_normalizedBase.startsWith('https://')) {
      return '${_normalizedBase.replaceFirst('https://', 'wss://')}/ws';
    }
    return '${_normalizedBase.replaceFirst('http://', 'ws://')}/ws';
  }

  Future<void> connect() async {
    if (_disposed) return;
    _reconnectTimer?.cancel();
    _connectionState = StudentConnectionState.connecting;
    _errorMessage = null;
    notifyListeners();

    try {
      final ws = await io.WebSocket.connect(_wsUrl)
          .timeout(const Duration(seconds: 5));
      if (_disposed) {
        await ws.close();
        return;
      }

      _socket = ws;
      _connectionState = StudentConnectionState.connected;
      _errorMessage = null;
      notifyListeners();

      ws.listen(
        (dynamic data) {
          if (data is! String) return;
          try {
            final decoded = jsonDecode(data);
            if (decoded is Map<String, dynamic> && decoded['type'] == 'state') {
              _applyRemoteState(decoded);
            }
          } catch (_) {}
        },
        onDone: _handleDisconnect,
        onError: (_) => _handleDisconnect(),
        cancelOnError: true,
      );
    } catch (e) {
      _errorMessage = 'Нет связи с тренером ($_normalizedBase)';
      _handleDisconnect();
    }
  }

  void _handleDisconnect() {
    if (_disposed) return;
    _socket = null;
    _connectionState = StudentConnectionState.reconnecting;
    notifyListeners();

    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 2), () {
      if (!_disposed) connect();
    });
  }

  void _send(Map<String, dynamic> message) {
    final ws = _socket;
    if (ws != null && ws.readyState == io.WebSocket.open) {
      try {
        ws.add(jsonEncode(message));
      } catch (_) {}
    }
  }

  void _applyRemoteState(Map<String, dynamic> msg) {
    _sessionMode =
        msg['mode'] == 'practice' ? SessionMode.practice : SessionMode.match;
    _studentSide = StudentSide.values.firstWhere(
      (s) => s.name == msg['studentSide'],
      orElse: () => StudentSide.black,
    );

    if (_studentSide != _lastAutoSide) {
      _lastAutoSide = _studentSide;
      if (!_userFlippedManually) {
        _orientation =
            _studentSide == StudentSide.white ? Side.white : Side.black;
      }
    }

    // Resolve piece pack (built-in or network-hosted custom pack from trainer).
    final packId = msg['piecePackId'] as String? ?? 'classic';
    final packExt = msg['piecePackExt'] as String? ?? 'svg';
    if (packId == PiecePack.classic.id) {
      _piecePack = PiecePack.classic;
    } else if (packId == PiecePack.contrast.id) {
      _piecePack = PiecePack.contrast;
    } else {
      _piecePack = PiecePack(
        id: packId,
        name: packId,
        source: PiecePackSource.networkHost,
        hostBaseUrl: _normalizedBase,
        fileExtension: packExt,
      );
    }

    final rawSnap = msg['snapshot'] as Map<String, dynamic>? ?? const {};
    final boardFen = rawSnap['boardFen'] as String? ?? '8/8/8/8/8/8/8/8';
    Board board;
    try {
      board = Board.parseFen(boardFen);
    } catch (_) {
      board = Board.empty;
    }
    final turn = rawSnap['turn'] == 'black' ? Side.black : Side.white;
    final lastFrom = Square.parse(rawSnap['lastFrom'] as String? ?? '');
    final lastTo = Square.parse(rawSnap['lastTo'] as String? ?? '');

    _isCheck = rawSnap['isCheck'] == true;
    _isCheckmate = rawSnap['isCheckmate'] == true;
    _isStalemate = rawSnap['isStalemate'] == true;
    _checkedKingSquare = Square.parse(rawSnap['checkedKing'] as String? ?? '');

    // Build a Position if legal so ChessBoardWidget's snapshot getters stay accurate.
    Position? validPos;
    try {
      final fen = rawSnap['fen'] as String?;
      if (fen != null) {
        validPos = Chess.fromSetup(Setup.parseFen(fen), ignoreImpossibleCheck: true);
      }
    } catch (_) {
      validPos = null;
    }

    _snapshot = SessionSnapshot(
      board: board,
      turn: turn,
      position: validPos,
      lastMoveFrom: lastFrom,
      lastMoveTo: lastTo,
      moveLabel: rawSnap['label'] as String?,
    );

    // Legal moves map from trainer.
    final nextLegal = <Square, Set<Square>>{};
    final rawLegal = msg['legalMoves'];
    if (rawLegal is Map) {
      for (final entry in rawLegal.entries) {
        final fromSq = Square.parse(entry.key.toString());
        if (fromSq == null || entry.value is! List) continue;
        final dests = <Square>{};
        for (final d in entry.value as List) {
          final sq = Square.parse(d.toString());
          if (sq != null) dests.add(sq);
        }
        if (dests.isNotEmpty) nextLegal[fromSq] = dests;
      }
    }
    _legalMoves = nextLegal;

    _showLegalMoveHints = msg['showLegalMoveHints'] != false;
    _viewIndex = msg['viewIndex'] as int? ?? 0;
    _totalSteps = msg['totalSteps'] as int? ?? 1;
    _isViewingHistory = msg['isViewingHistory'] == true;

    // Annotations.
    final rawAnn = msg['annotations'] as Map<String, dynamic>? ?? const {};
    final arrows = <BoardArrow>[];
    final rawArrows = rawAnn['arrows'];
    if (rawArrows is List) {
      for (final a in rawArrows) {
        if (a is Map<String, dynamic>) {
          final parsed = BoardArrow.fromJson(a);
          if (parsed != null) arrows.add(parsed);
        }
      }
    }
    final marks = <Square, SquareMark>{};
    final rawMarks = rawAnn['marks'];
    if (rawMarks is Map) {
      for (final entry in rawMarks.entries) {
        final sq = Square.parse(entry.key.toString());
        if (sq != null && entry.value is Map<String, dynamic>) {
          final parsed = SquareMark.fromJson(entry.value as Map<String, dynamic>);
          if (!parsed.isEmpty) marks[sq] = parsed;
        }
      }
    }
    _annotations = BoardAnnotations(
      arrows: List.unmodifiable(arrows),
      marks: Map.unmodifiable(marks),
    );

    _studentArrowsEnabled = msg['studentArrowsEnabled'] != false;
    if (!_studentArrowsEnabled && _toolMode == ToolMode.arrow) {
      _toolMode = ToolMode.move;
    }
    _selectedSquare = null;

    notifyListeners();
  }

  bool _canMovePiece(Piece? piece) {
    if (piece == null || _isViewingHistory) return false;
    if (_studentSide == StudentSide.both) return true;
    if (_studentSide == StudentSide.white) return piece.color == Side.white;
    return piece.color == Side.black;
  }

  Set<Square> _legalMovesFor(Square sq) {
    final piece = _snapshot.board.pieceAt(sq);
    if (!_canMovePiece(piece)) return const {};
    return _legalMoves[sq] ?? const {};
  }

  bool isPromotionMove(Square from, Square to) {
    final piece = _snapshot.board.pieceAt(from);
    if (piece == null || piece.role != Role.pawn) return false;
    if (!_legalMovesFor(from).contains(to)) return false;
    return (piece.color == Side.white && to.rank == Rank.eighth) ||
        (piece.color == Side.black && to.rank == Rank.first);
  }

  /// Returns `(needsPromotion, from, to)` when a move is triggered by tapping.
  (bool, Square?, Square?) tapSquareForMove(Square square) {
    if (_isViewingHistory) return (false, null, null);

    if (_selectedSquare == null) {
      if (_legalMovesFor(square).isNotEmpty) {
        _selectedSquare = square;
        notifyListeners();
      }
      return (false, null, null);
    }

    if (_selectedSquare == square) {
      _selectedSquare = null;
      notifyListeners();
      return (false, null, null);
    }

    final from = _selectedSquare!;
    if (_legalMovesFor(from).contains(square)) {
      if (isPromotionMove(from, square)) {
        return (true, from, square);
      }
      sendMove(from, square);
      return (false, from, square);
    }

    if (_legalMovesFor(square).isNotEmpty) {
      _selectedSquare = square;
    } else {
      _selectedSquare = null;
    }
    notifyListeners();
    return (false, null, null);
  }

  void sendMove(Square from, Square to, {Role? promotion}) {
    if (!_legalMovesFor(from).contains(to)) return;
    _selectedSquare = null;
    notifyListeners();
    _send({
      'type': 'move',
      'from': from.name,
      'to': to.name,
      if (promotion != null) 'promotion': promotion.name,
    });
  }

  void sendArrow(Square from, Square to, {Square? via}) {
    if (!_studentArrowsEnabled || from == to) return;
    _send({
      'type': 'arrow',
      'from': from.name,
      'to': to.name,
      'color': _activeArrowColor.name,
      if (via != null) 'via': via.name,
    });
  }

  void clearMyArrows() {
    _send({'type': 'clear_student_arrows'});
  }

  void setToolMode(ToolMode mode) {
    if (mode == ToolMode.arrow && !_studentArrowsEnabled) return;
    if (mode != ToolMode.move && mode != ToolMode.arrow) return;
    _toolMode = mode;
    _selectedSquare = null;
    notifyListeners();
  }

  void setActiveArrowColor(ArrowColor color) {
    _activeArrowColor = color;
    notifyListeners();
  }

  void flipBoard() {
    _orientation = _orientation.opposite;
    _userFlippedManually = true;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _reconnectTimer?.cancel();
    _socket?.close();
    super.dispose();
  }
}
