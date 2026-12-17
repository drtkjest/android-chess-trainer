import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/board_annotations.dart';
import '../../../../../domain/models/piece_pack.dart';
import '../../../../../domain/models/session_snapshot.dart';
import '../../../../../domain/models/trainer_mode.dart';
import '../../../../core/pieces/piece_widget.dart';
import '../../../../core/theme/app_theme.dart';
import 'board_annotation_painter.dart';

/// Interactive 8x8 chess board supporting:
/// - Scroll-safe pointer handling (never hijacked by vertical page scrolling)
/// - Tap and drag-and-drop piece movement
/// - Live arrow drawing including trajectory-aware L-shaped knight arrows
/// - Tap-to-mark (dark-gray cross, circle, translucent green/red/blue/purple fill)
/// - Practice board editing (tap to place/erase, drag to reposition or discard)
/// - Calm burgundy check highlight and fallen-king checkmate badge
class ChessBoardWidget extends StatefulWidget {
  const ChessBoardWidget({
    super.key,
    required this.snapshot,
    required this.orientation,
    required this.toolMode,
    required this.annotations,
    required this.activeArrowColor,
    required this.piecePack,
    required this.selectedSquare,
    required this.legalDestinations,
    required this.showLegalMoveHints,
    required this.isViewingHistory,
    required this.onTapMoveSquare,
    required this.onDragMove,
    required this.onDrawArrow,
    required this.onTapMarkSquare,
    required this.onTapEditSquare,
    required this.onDragEditPiece,
    this.onBoardInteractionChanged,
  });

  final SessionSnapshot snapshot;
  final Side orientation;
  final ToolMode toolMode;
  final BoardAnnotations annotations;
  final ArrowColor activeArrowColor;
  final PiecePack piecePack;
  final Square? selectedSquare;
  final Set<Square> legalDestinations;
  final bool showLegalMoveHints;
  final bool isViewingHistory;

  final void Function(Square square) onTapMoveSquare;
  final void Function(Square from, Square to) onDragMove;
  final void Function(Square from, Square to, {Square? via}) onDrawArrow;
  final void Function(Square square) onTapMarkSquare;
  final void Function(Square square) onTapEditSquare;
  final void Function(Square from, Square? to) onDragEditPiece;
  final ValueChanged<bool>? onBoardInteractionChanged;

  @override
  State<ChessBoardWidget> createState() => _ChessBoardWidgetState();
}

class _ChessBoardWidgetState extends State<ChessBoardWidget> {
  int? _activePointerId;
  Offset? _pointerDownPos;
  Square? _pointerDownSquare;
  bool _hasDragged = false;

  Square? _arrowStart;
  Square? _arrowHover;
  final List<Square> _arrowVisitedSquares = [];

  Square? _dragOrigin;
  Piece? _dragPiece;
  Offset? _dragPosition;

  Square? _offsetToSquare(Offset localPosition, double boardSize) {
    if (localPosition.dx < 0 ||
        localPosition.dy < 0 ||
        localPosition.dx >= boardSize ||
        localPosition.dy >= boardSize) {
      return null;
    }
    final sqSize = boardSize / 8;
    final col = (localPosition.dx / sqSize).floor().clamp(0, 7);
    final row = (localPosition.dy / sqSize).floor().clamp(0, 7);

    final file = widget.orientation == Side.white ? col : 7 - col;
    final rank = widget.orientation == Side.white ? 7 - row : row;
    return Square.fromCoords(File(file), Rank(rank));
  }

  /// Determines which corner square the trainer's finger traced for a knight
  /// jump (1×2 or 2×1), so the L-arrow bends naturally in the traced direction.
  Square? _detectKnightElbow(Square from, Square to) {
    final df = (to.file.value - from.file.value).abs();
    final dr = (to.rank.value - from.rank.value).abs();
    if (!((df == 1 && dr == 2) || (df == 2 && dr == 1))) {
      return null;
    }

    final verticalCorner = Square.fromCoords(from.file, to.rank);
    final horizontalCorner = Square.fromCoords(to.file, from.rank);

    // 1. Direct pass through either corner square (prefer the most recently visited).
    for (int i = _arrowVisitedSquares.length - 1; i >= 0; i--) {
      final sq = _arrowVisitedSquares[i];
      if (sq == verticalCorner) return verticalCorner;
      if (sq == horizontalCorner) return horizontalCorner;
    }

    // 2. Check initial orthogonal step from `from` (vertical vs horizontal).
    for (final sq in _arrowVisitedSquares) {
      if (sq == from || sq == to) continue;
      if (sq.file == from.file && sq.rank != from.rank) {
        return verticalCorner;
      }
      if (sq.rank == from.rank && sq.file != from.file) {
        return horizontalCorner;
      }
    }

    // 3. Fallback for direct diagonal drag: longer leg first.
    return dr > df ? verticalCorner : horizontalCorner;
  }

  void _handlePointerDown(PointerDownEvent event, double boardSize) {
    if (_activePointerId != null) return;
    final sq = _offsetToSquare(event.localPosition, boardSize);
    if (sq == null) return;

    _activePointerId = event.pointer;
    _pointerDownPos = event.localPosition;
    _pointerDownSquare = sq;
    _hasDragged = false;
    _arrowVisitedSquares.clear();

    widget.onBoardInteractionChanged?.call(true);

    if (widget.toolMode == ToolMode.arrow) {
      setState(() {
        _arrowStart = sq;
        _arrowHover = sq;
        _arrowVisitedSquares.add(sq);
      });
    }
  }

  void _handlePointerMove(PointerMoveEvent event, double boardSize) {
    if (event.pointer != _activePointerId || _pointerDownPos == null) return;

    final sqSize = boardSize / 8;
    final movedDistance = (event.localPosition - _pointerDownPos!).distance;
    final currentSq = _offsetToSquare(event.localPosition, boardSize);

    if (!_hasDragged && movedDistance >= sqSize * 0.16) {
      _hasDragged = true;

      if (widget.toolMode == ToolMode.move &&
          !widget.isViewingHistory &&
          _pointerDownSquare != null) {
        final origin = _pointerDownSquare!;
        final piece = widget.snapshot.board.pieceAt(origin);
        if (piece != null) {
          if (widget.selectedSquare != origin) {
            widget.onTapMoveSquare(origin);
          }
          setState(() {
            _dragOrigin = origin;
            _dragPiece = piece;
            _dragPosition = event.localPosition;
          });
          return;
        }
      } else if (widget.toolMode == ToolMode.edit &&
          _pointerDownSquare != null) {
        final origin = _pointerDownSquare!;
        final piece = widget.snapshot.board.pieceAt(origin);
        if (piece != null) {
          setState(() {
            _dragOrigin = origin;
            _dragPiece = piece;
            _dragPosition = event.localPosition;
          });
          return;
        }
      }
    }

    if (widget.toolMode == ToolMode.arrow && _arrowStart != null) {
      if (currentSq != null && currentSq != _arrowHover) {
        setState(() {
          _arrowHover = currentSq;
          if (_arrowVisitedSquares.isEmpty ||
              _arrowVisitedSquares.last != currentSq) {
            _arrowVisitedSquares.add(currentSq);
          }
        });
      }
      return;
    }

    if (_dragOrigin != null) {
      setState(() => _dragPosition = event.localPosition);
    }
  }

  void _handlePointerUp(PointerUpEvent event, double boardSize) {
    if (event.pointer != _activePointerId) return;

    final startSquare = _pointerDownSquare;
    final wasDrag = _hasDragged;
    final dropSquare = _offsetToSquare(event.localPosition, boardSize);

    final arrowStart = _arrowStart;
    final arrowEnd = _arrowHover;
    final knightElbow = (arrowStart != null &&
            arrowEnd != null &&
            arrowStart != arrowEnd)
        ? _detectKnightElbow(arrowStart, arrowEnd)
        : null;

    final dragOrigin = _dragOrigin;

    _resetPointerState();

    if (widget.toolMode == ToolMode.arrow) {
      if (arrowStart != null && arrowEnd != null && arrowStart != arrowEnd) {
        widget.onDrawArrow(arrowStart, arrowEnd, via: knightElbow);
      }
      return;
    }

    if (!wasDrag || (dragOrigin == null && dropSquare == startSquare)) {
      if (startSquare != null) {
        switch (widget.toolMode) {
          case ToolMode.move:
            widget.onTapMoveSquare(startSquare);
          case ToolMode.mark:
            widget.onTapMarkSquare(startSquare);
          case ToolMode.edit:
            widget.onTapEditSquare(startSquare);
          case ToolMode.arrow:
            break;
        }
      }
      return;
    }

    if (dragOrigin != null) {
      if (widget.toolMode == ToolMode.move) {
        if (dropSquare != null && dropSquare != dragOrigin) {
          widget.onDragMove(dragOrigin, dropSquare);
        }
      } else if (widget.toolMode == ToolMode.edit) {
        if (dropSquare != dragOrigin) {
          widget.onDragEditPiece(dragOrigin, dropSquare);
        }
      }
    }
  }

  void _handlePointerCancel(PointerCancelEvent event) {
    if (event.pointer != _activePointerId) return;
    _resetPointerState();
  }

  void _resetPointerState() {
    widget.onBoardInteractionChanged?.call(false);
    setState(() {
      _activePointerId = null;
      _pointerDownPos = null;
      _pointerDownSquare = null;
      _hasDragged = false;
      _arrowStart = null;
      _arrowHover = null;
      _arrowVisitedSquares.clear();
      _dragOrigin = null;
      _dragPiece = null;
      _dragPosition = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final boardSize = constraints.biggest.shortestSide;
          final sqSize = boardSize / 8;

          final checkedKingSquare = widget.snapshot.isCheck
              ? widget.snapshot.board.kingOf(widget.snapshot.turn)
              : null;
          final matedKingSquare =
              widget.snapshot.isCheckmate ? checkedKingSquare : null;

          final previewArrow = (_arrowStart != null &&
                  _arrowHover != null &&
                  _arrowStart != _arrowHover)
              ? BoardArrow(
                  from: _arrowStart!,
                  to: _arrowHover!,
                  color: widget.activeArrowColor,
                  via: _detectKnightElbow(_arrowStart!, _arrowHover!),
                )
              : null;

          return ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => _handlePointerDown(e, boardSize),
              onPointerMove: (e) => _handlePointerMove(e, boardSize),
              onPointerUp: (e) => _handlePointerUp(e, boardSize),
              onPointerCancel: _handlePointerCancel,
              child: SizedBox(
                width: boardSize,
                height: boardSize,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Layer 1: 8x8 board squares + coordinates + calm burgundy check tint.
                    _buildSquaresGrid(sqSize, checkedKingSquare),

                    // Layer 2: Translucent square fills underneath pieces.
                    IgnorePointer(
                      child: CustomPaint(
                        size: Size.square(boardSize),
                        painter: SquareFillPainter(
                          marks: widget.annotations.marks,
                          orientation: widget.orientation,
                        ),
                      ),
                    ),

                    // Layer 3: Chess pieces (with fallen king + # badge on checkmate).
                    _buildPiecesLayer(sqSize, matedKingSquare),

                    // Layer 4: Legal move hints (dots & capture rings).
                    if (widget.showLegalMoveHints &&
                        widget.legalDestinations.isNotEmpty)
                      _buildMoveHintsLayer(sqSize),

                    // Layer 5: Symbols (×, ○) and arrows on top.
                    IgnorePointer(
                      child: CustomPaint(
                        size: Size.square(boardSize),
                        painter: BoardOverlayPainter(
                          annotations: widget.annotations,
                          orientation: widget.orientation,
                          previewArrow: previewArrow,
                        ),
                      ),
                    ),

                    // Layer 6: Floating dragged piece under the finger.
                    if (_dragPiece != null && _dragPosition != null)
                      Positioned(
                        left: _dragPosition!.dx - sqSize * 0.6,
                        top: _dragPosition!.dy - sqSize * 0.72,
                        child: IgnorePointer(
                          child: Opacity(
                            opacity: 0.92,
                            child: ChessPieceWidget(
                              piece: _dragPiece!,
                              pack: widget.piecePack,
                              size: sqSize * 1.2,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSquaresGrid(double sqSize, Square? checkedKingSquare) {
    return Column(
      children: List.generate(8, (row) {
        return Row(
          children: List.generate(8, (col) {
            final file = widget.orientation == Side.white ? col : 7 - col;
            final rank = widget.orientation == Side.white ? 7 - row : row;
            final square = Square.fromCoords(File(file), Rank(rank));
            final isLight = (file + rank).isOdd;

            final isLastMove = square == widget.snapshot.lastMoveFrom ||
                square == widget.snapshot.lastMoveTo;
            final isSelected = square == widget.selectedSquare;
            final isCheckedKing = square == checkedKingSquare;

            Color bg = isLight ? AppTheme.lightSquare : AppTheme.darkSquare;
            if (isLastMove) {
              bg = isLight ? AppTheme.lastMoveLight : AppTheme.lastMoveDark;
            }

            final coordColor = isCheckedKing
                ? Colors.white70
                : (isLight ? AppTheme.darkSquare : AppTheme.lightSquare);

            return Container(
              width: sqSize,
              height: sqSize,
              color: bg,
              child: Stack(
                children: [
                  if (isCheckedKing)
                    Container(
                      decoration: BoxDecoration(
                        // Calm burgundy highlight layered over the square color (no black background).
                        color: const Color(0xA67F1D2C),
                        border: Border.all(
                          color: const Color(0xCC9F1239),
                          width: 2.0,
                        ),
                      ),
                    ),
                  if (isSelected)
                    Container(color: AppTheme.selectedSquare),
                  if (col == 0)
                    Positioned(
                      top: 2,
                      left: 3,
                      child: Text(
                        '${rank + 1}',
                        style: TextStyle(
                          fontSize: sqSize * 0.22,
                          fontWeight: FontWeight.w700,
                          color: coordColor,
                          height: 1.0,
                        ),
                      ),
                    ),
                  if (row == 7)
                    Positioned(
                      bottom: 2,
                      right: 3,
                      child: Text(
                        String.fromCharCode('a'.codeUnitAt(0) + file),
                        style: TextStyle(
                          fontSize: sqSize * 0.22,
                          fontWeight: FontWeight.w700,
                          color: coordColor,
                          height: 1.0,
                        ),
                      ),
                    ),
                ],
              ),
            );
          }),
        );
      }),
    );
  }

  Widget _buildPiecesLayer(double sqSize, Square? matedKingSquare) {
    final children = <Widget>[];
    for (final (square, piece) in widget.snapshot.board.pieces) {
      if (square == _dragOrigin) continue;

      final rect = squareRect(square, sqSize, widget.orientation);
      final isMatedKing = square == matedKingSquare;

      Widget pieceWidget = Padding(
        padding: EdgeInsets.all(sqSize * 0.05),
        child: ChessPieceWidget(
          piece: piece,
          pack: widget.piecePack,
        ),
      );

      if (isMatedKing) {
        // Classic fallen-king checkmate gesture + crisp `#` mate sticker badge.
        pieceWidget = Stack(
          clipBehavior: Clip.none,
          children: [
            Transform.translate(
              offset: Offset(sqSize * 0.04, sqSize * 0.08),
              child: Transform.rotate(
                angle: 1.15, // ~66 degrees tipped over
                child: pieceWidget,
              ),
            ),
            Positioned(
              top: 2,
              right: 2,
              child: Container(
                width: sqSize * 0.36,
                height: sqSize * 0.36,
                decoration: BoxDecoration(
                  color: const Color(0xFF8E1B2B),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x55000000),
                      blurRadius: 3,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Text(
                  '#',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: sqSize * 0.22,
                    fontWeight: FontWeight.w900,
                    height: 1.0,
                  ),
                ),
              ),
            ),
          ],
        );
      }

      children.add(
        Positioned(
          left: rect.left,
          top: rect.top,
          width: sqSize,
          height: sqSize,
          child: pieceWidget,
        ),
      );
    }
    return IgnorePointer(child: Stack(children: children));
  }

  Widget _buildMoveHintsLayer(double sqSize) {
    final children = <Widget>[];
    for (final dest in widget.legalDestinations) {
      final rect = squareRect(dest, sqSize, widget.orientation);
      final isCapture = widget.snapshot.board.pieceAt(dest) != null;

      children.add(
        Positioned(
          left: rect.left,
          top: rect.top,
          width: sqSize,
          height: sqSize,
          child: Center(
            child: isCapture
                ? Container(
                    width: sqSize * 0.88,
                    height: sqSize * 0.88,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0x66000000),
                        width: sqSize * 0.1,
                      ),
                    ),
                  )
                : Container(
                    width: sqSize * 0.30,
                    height: sqSize * 0.30,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0x55000000),
                    ),
                  ),
          ),
        ),
      );
    }
    return IgnorePointer(child: Stack(children: children));
  }
}
