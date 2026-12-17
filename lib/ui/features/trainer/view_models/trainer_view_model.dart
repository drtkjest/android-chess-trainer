import 'dart:convert';
import 'dart:io' as io;

import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';

import '../../../../data/repositories/piece_pack_repository.dart';
import '../../../../data/repositories/training_practice_repository.dart';
import '../../../../data/services/lan_server_service.dart';
import '../../../../data/services/student_web_client.dart';
import '../../../../domain/models/board_annotations.dart';
import '../../../../domain/models/piece_pack.dart';
import '../../../../domain/models/session_snapshot.dart';
import '../../../../domain/models/trainer_mode.dart';
import '../../../../domain/models/training_practice.dart';
import '../../../../domain/services/chess_rules_service.dart';
import '../../../core/pieces/classic_piece_svgs.dart';

/// Result of attempting to play a move from UI interaction.
enum MoveAttemptOutcome {
  moved,
  needsPromotion,
  blockedByHistoryView,
  illegal,
}

/// Manages all state for the Chess Trainer screen (Match & Practice modes,
/// replay history vs real undo, non-overlapping arrows, marks, editor,
/// saved training practices, custom piece packs, and embedded LAN WebSocket sync).
class TrainerViewModel extends ChangeNotifier {
  TrainerViewModel({
    ChessRulesService rulesService = const ChessRulesService(),
    TrainingPracticeRepository? practiceRepository,
    PiecePackRepository? piecePackRepository,
    SessionMode initialMode = SessionMode.match,
    bool autoLoadStorage = true,
  })  : _rules = rulesService,
        _practiceRepo = practiceRepository ?? TrainingPracticeRepository(),
        _piecePackRepo = piecePackRepository ?? PiecePackRepository(),
        _sessionMode = initialMode {
    _initSession(initialMode, notify: false);
    if (autoLoadStorage) {
      loadPersistedData();
    }
  }

  final ChessRulesService _rules;
  final TrainingPracticeRepository _practiceRepo;
  final PiecePackRepository _piecePackRepo;

  SessionMode _sessionMode;
  ToolMode _toolMode = ToolMode.move;
  Side _boardOrientation = Side.white;
  bool _showLegalMoveHints = true;
  bool _studentArrowsEnabled = true;
  StudentSide _studentSide = StudentSide.black;

  List<SessionSnapshot> _history = [];
  int _viewIndex = 0;

  BoardAnnotations _annotations = const BoardAnnotations();
  ArrowColor _activeArrowColor = ArrowColor.green;
  SquareMarkType _activeMarkType = SquareMarkType.cross;

  Square? _selectedSquare;
  Piece? _selectedEditorPiece = Piece.whiteQueen;

  PiecePack _piecePack = PiecePack.classic;
  List<PiecePack> _customPiecePacks = const [];
  List<TrainingPractice> _savedPractices = const [];

  // --- Embedded LAN Server state ---
  LanServerService? _lanServer;
  int _connectedStudentsCount = 0;
  List<LanEndpoint> _serverEndpoints = const [];
  LanEndpoint? _selectedEndpoint;
  String? _serverError;
  bool _disposed = false;

  // --- Getters ---

  SessionMode get sessionMode => _sessionMode;
  ToolMode get toolMode => _toolMode;
  Side get boardOrientation => _boardOrientation;
  bool get showLegalMoveHints => _showLegalMoveHints;
  bool get studentArrowsEnabled => _studentArrowsEnabled;
  StudentSide get studentSide => _studentSide;

  bool get isServerRunning => _lanServer?.isRunning ?? false;
  int get connectedStudentsCount => _connectedStudentsCount;
  List<LanEndpoint> get serverEndpoints => List.unmodifiable(_serverEndpoints);
  LanEndpoint? get selectedEndpoint => _selectedEndpoint;
  String? get serverError => _serverError;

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

  List<PiecePack> get allPiecePacks => [
        ...PiecePack.builtInPacks,
        ..._customPiecePacks,
      ];

  List<TrainingPractice> practicesByCategory(TrainingCategory category) {
    final saved = _savedPractices.where((p) => p.category == category);
    final builtIn = TrainingPractice.builtInPractices
        .where((p) => p.category == category);
    return [...saved, ...builtIn];
  }

  Set<Square> get legalDestinations {
    if (_selectedSquare == null ||
        _toolMode != ToolMode.move ||
        isViewingHistory) {
      return const {};
    }
    return _rules.legalDestinationsFor(currentSnapshot, _selectedSquare!);
  }

  /// Loads user-saved practices and imported custom piece packs from device storage.
  Future<void> loadPersistedData() async {
    try {
      final practices = await _practiceRepo.loadSaved();
      final packs = await _piecePackRepo.loadCustomPacks();
      if (_disposed) return;
      _savedPractices = practices;
      _customPiecePacks = packs;
      notifyListeners();
    } catch (_) {}
  }

  void _emitAndSync() {
    if (_disposed) return;
    notifyListeners();
    _lanServer?.broadcastState();
  }

  // --- Training Practices (Маты и Задачи) ---

  void loadTrainingPractice(TrainingPractice practice) {
    _sessionMode = SessionMode.practice;
    _studentSide = StudentSide.both;
    _selectedSquare = null;
    _annotations = practice.annotations;

    final snapshot =
        _rules.buildSnapshotFromBoard(practice.board, practice.turn);
    _history = [snapshot];
    _viewIndex = 0;
    // Start in Move tool so trainer & student can immediately play/solve it.
    _toolMode = ToolMode.move;
    _emitAndSync();
  }

  Future<TrainingPractice> saveCurrentAsPractice({
    required String title,
    required TrainingCategory category,
    String description = '',
    bool includeAnnotations = true,
  }) async {
    final snap = currentSnapshot;
    final practice = TrainingPractice(
      id: 'user_${DateTime.now().millisecondsSinceEpoch}',
      title: title.trim(),
      description: description.trim(),
      category: category,
      boardFen: snap.board.fen,
      turn: snap.turn,
      isBuiltIn: false,
      annotations: includeAnnotations ? _annotations : const BoardAnnotations(),
    );

    _savedPractices = [practice, ..._savedPractices];
    notifyListeners();
    await _practiceRepo.saveAll(_savedPractices);
    return practice;
  }

  Future<void> deleteSavedPractice(String id) async {
    _savedPractices = _savedPractices.where((p) => p.id != id).toList();
    notifyListeners();
    await _practiceRepo.saveAll(_savedPractices);
  }

  // --- Custom Piece Packs ---

  Future<PiecePackImportResult> importPiecePackFromZip({
    required Uint8List zipBytes,
    required String name,
  }) async {
    final result = await _piecePackRepo.importFromZipBytes(
      zipBytes: zipBytes,
      packName: name,
    );
    if (result.pack != null) {
      _customPiecePacks = [..._customPiecePacks, result.pack!];
      _piecePack = result.pack!;
      _emitAndSync();
    }
    return result;
  }

  Future<PiecePackImportResult> importPiecePackFromFiles({
    required List<({String name, Uint8List bytes})> files,
    required String name,
  }) async {
    final result = await _piecePackRepo.importFromFiles(
      files: files,
      packName: name,
    );
    if (result.pack != null) {
      _customPiecePacks = [..._customPiecePacks, result.pack!];
      _piecePack = result.pack!;
      _emitAndSync();
    }
    return result;
  }

  Future<void> deleteCustomPiecePack(String packId) async {
    await _piecePackRepo.deleteCustomPack(packId);
    _customPiecePacks =
        _customPiecePacks.where((p) => p.id != packId).toList();
    if (_piecePack.id == packId) {
      _piecePack = PiecePack.classic;
    }
    _emitAndSync();
  }

  // --- LAN Server lifecycle ---

  Future<void> startLanServer({int preferredPort = 8080}) async {
    _serverError = null;
    try {
      _lanServer ??= LanServerService(
        htmlBuilder: StudentWebClient.buildHtml,
        pieceAssetProvider: _providePieceAsset,
        statePayloadProvider: toSyncPayload,
        modeProvider: () => _sessionMode.name,
        onClientMessage: _handleStudentMessage,
        onClientCountChanged: (count) {
          _connectedStudentsCount = count;
          if (!_disposed) notifyListeners();
        },
      );

      final endpoints = await _lanServer!.start(preferredPort: preferredPort);
      _serverEndpoints = endpoints;
      _selectedEndpoint = endpoints.isNotEmpty ? endpoints.first : null;
      _emitAndSync();
    } catch (e) {
      _serverError = 'Не удалось запустить сервер: $e';
      notifyListeners();
    }
  }

  Future<void> refreshServerEndpoints() async {
    if (_lanServer == null || !_lanServer!.isRunning) return;
    _serverError = null;
    final endpoints = await _lanServer!.refreshEndpoints();
    _serverEndpoints = endpoints;
    if (endpoints.isEmpty) {
      _selectedEndpoint = null;
    } else if (_selectedEndpoint == null ||
        !endpoints.any((e) => e.url == _selectedEndpoint!.url)) {
      _selectedEndpoint = endpoints.first;
    }
    notifyListeners();
  }

  void selectEndpoint(LanEndpoint endpoint) {
    _selectedEndpoint = endpoint;
    notifyListeners();
  }

  Future<void> stopLanServer() async {
    await _lanServer?.stop();
    _serverEndpoints = const [];
    _selectedEndpoint = null;
    _connectedStudentsCount = 0;
    _serverError = null;
    notifyListeners();
  }

  void setStudentSide(StudentSide side) {
    if (_studentSide == side) return;
    _studentSide = side;
    _emitAndSync();
  }

  PieceAssetResponse? _providePieceAsset(String pieceCode) {
    if (!PiecePack.allPieceCodes.contains(pieceCode)) return null;

    if (_piecePack.source == PiecePackSource.localDirectory &&
        !kIsWeb &&
        _piecePack.directoryPath != null) {
      final sep = io.Platform.pathSeparator;
      final file = io.File(
        '${_piecePack.directoryPath}$sep$pieceCode.${_piecePack.fileExtension}',
      );
      if (file.existsSync()) {
        final isPng = _piecePack.fileExtension.toLowerCase() == 'png';
        return PieceAssetResponse(
          bytes: file.readAsBytesSync(),
          contentType: isPng
              ? io.ContentType('image', 'png')
              : io.ContentType('image', 'svg+xml', charset: 'utf-8'),
        );
      }
    }

    final svg = BuiltInPieceSvgs.svgFor(
      pieceCode,
      highContrast: _piecePack.source == PiecePackSource.builtInContrast,
    );
    return PieceAssetResponse(
      bytes: utf8.encode(svg),
      contentType: io.ContentType('image', 'svg+xml', charset: 'utf-8'),
    );
  }

  void _handleStudentMessage(StudentClientMessage message) {
    switch (message.type) {
      case 'move':
        _handleStudentMove(message.payload);
      case 'arrow':
        _handleStudentArrow(message.payload);
      case 'clear_student_arrows':
        clearStudentArrows();
    }
  }

  void _handleStudentMove(Map<String, dynamic> payload) {
    if (isViewingHistory) return;
    final from = Square.parse(payload['from'] as String? ?? '');
    final to = Square.parse(payload['to'] as String? ?? '');
    if (from == null || to == null) return;

    final piece = currentSnapshot.board.pieceAt(from);
    if (piece == null) return;

    if (_studentSide == StudentSide.white && piece.color != Side.white) return;
    if (_studentSide == StudentSide.black && piece.color != Side.black) return;

    Role? promotion;
    final promoName = payload['promotion'] as String?;
    if (promoName != null) {
      promotion = switch (promoName) {
        'queen' => Role.queen,
        'rook' => Role.rook,
        'bishop' => Role.bishop,
        'knight' => Role.knight,
        _ => null,
      };
    }

    tryMove(from, to, promotion: promotion);
  }

  void _handleStudentArrow(Map<String, dynamic> payload) {
    if (!_studentArrowsEnabled) return;
    final from = Square.parse(payload['from'] as String? ?? '');
    final to = Square.parse(payload['to'] as String? ?? '');
    if (from == null || to == null || from == to) return;

    final colorName = payload['color'] as String?;
    final color = ArrowColor.values.firstWhere(
      (c) => c.name == colorName,
      orElse: () => ArrowColor.blue,
    );
    final via = Square.parse(payload['via'] as String? ?? '');

    toggleArrow(
      from,
      to,
      author: AnnotationAuthor.student,
      colorOverride: color,
      via: via,
    );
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
      if (_studentSide == StudentSide.both) {
        _studentSide = StudentSide.black;
      }
    } else {
      _history = [_rules.createEmptyPractice(turn: Side.white)];
      _toolMode = ToolMode.edit;
      _selectedEditorPiece = Piece.whiteQueen;
      _studentSide = StudentSide.both;
    }
    _viewIndex = 0;

    if (notify) _emitAndSync();
  }

  void setToolMode(ToolMode mode) {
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
    _emitAndSync();
  }

  void toggleStudentArrowsEnabled() {
    _studentArrowsEnabled = !_studentArrowsEnabled;
    _emitAndSync();
  }

  void setPiecePack(PiecePack pack) {
    if (_piecePack.id == pack.id) return;
    _piecePack = pack;
    _emitAndSync();
  }

  // --- Moving pieces ---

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
    _annotations = const BoardAnnotations();
    _emitAndSync();
    return MoveAttemptOutcome.moved;
  }

  // --- History: Replay (picture only) vs Real Undo ---

  void goToFirst() {
    if (_viewIndex == 0) return;
    _viewIndex = 0;
    _selectedSquare = null;
    _emitAndSync();
  }

  void stepBack() {
    if (!canStepBack) return;
    _viewIndex--;
    _selectedSquare = null;
    _emitAndSync();
  }

  void stepForward() {
    if (!canStepForward) return;
    _viewIndex++;
    _selectedSquare = null;
    _emitAndSync();
  }

  void goToLatest() {
    if (!isViewingHistory) return;
    _viewIndex = _history.length - 1;
    _selectedSquare = null;
    _emitAndSync();
  }

  void jumpToIndex(int index) {
    final clamped = index.clamp(0, _history.length - 1);
    if (clamped == _viewIndex) return;
    _viewIndex = clamped;
    _selectedSquare = null;
    _emitAndSync();
  }

  void undoLastMove() {
    if (!canUndo) return;
    _history = _history.sublist(0, _history.length - 1);
    _viewIndex = _history.length - 1;
    _selectedSquare = null;
    _annotations = const BoardAnnotations();
    _emitAndSync();
  }

  void continueFromViewedPosition() {
    if (!isViewingHistory) return;
    _history = _history.sublist(0, _viewIndex + 1);
    _selectedSquare = null;
    _annotations = const BoardAnnotations();
    _emitAndSync();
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
    _emitAndSync();
  }

  void toggleMark(Square square) {
    _annotations = _annotations.toggleMark(square, _activeMarkType);
    _emitAndSync();
  }

  void clearAllAnnotations() {
    if (_annotations.isEmpty) return;
    _annotations = _annotations.clearAll();
    _emitAndSync();
  }

  void clearStudentArrows() {
    _annotations = _annotations.clearByAuthor(AnnotationAuthor.student);
    _emitAndSync();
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

  void setPracticeTurn(Side side) {
    if (_sessionMode != SessionMode.practice) return;
    if (currentSnapshot.turn == side) return;
    _replacePracticePosition(currentSnapshot.board, side);
  }

  void clearPracticeBoard() {
    if (_sessionMode != SessionMode.practice) return;
    _annotations = const BoardAnnotations();
    _replacePracticePosition(Board.empty, Side.white);
  }

  void fillStandardPracticeBoard() {
    if (_sessionMode != SessionMode.practice) return;
    _replacePracticePosition(Board.standard, Side.white);
  }

  void _replacePracticePosition(Board nextBoard, Side turn) {
    final snapshot = _rules.buildSnapshotFromBoard(nextBoard, turn);
    _history = [snapshot];
    _viewIndex = 0;
    _selectedSquare = null;
    _emitAndSync();
  }

  // --- Network sync snapshot ---

  Map<String, dynamic> toSyncPayload() {
    final snap = currentSnapshot;
    final checkedKing = snap.isCheck ? snap.board.kingOf(snap.turn) : null;

    final legalMovesMap = <String, List<String>>{};
    if (!isViewingHistory) {
      for (final (sq, _) in snap.board.pieces) {
        final dests = _rules.legalDestinationsFor(snap, sq);
        if (dests.isNotEmpty) {
          legalMovesMap[sq.name] = dests.map((d) => d.name).toList();
        }
      }
    }

    return {
      'mode': _sessionMode.name,
      'studentSide': _studentSide.name,
      'piecePackId': _piecePack.id,
      'piecePackExt': _piecePack.fileExtension,
      'snapshot': {
        ...snap.toJson(),
        if (checkedKing != null) 'checkedKing': checkedKing.name,
      },
      'legalMoves': legalMovesMap,
      'showLegalMoveHints': _showLegalMoveHints,
      'viewIndex': _viewIndex,
      'totalSteps': _history.length,
      'isViewingHistory': isViewingHistory,
      'annotations': _annotations.toJson(),
      'studentArrowsEnabled': _studentArrowsEnabled,
    };
  }

  @override
  void dispose() {
    _disposed = true;
    _lanServer?.stop();
    super.dispose();
  }
}
