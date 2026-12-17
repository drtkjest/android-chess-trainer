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
/// - Tap and drag-and-drop piece movement
/// - Live arrow drawing with non-overlapping rendering
/// - Tap-to-mark (dark-gray cross, circle, translucent green/red fill)
/// - Practice board editing (tap to place/erase, drag to reposition or discard)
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
  final void Function(Square from, Square to) onDrawArrow;
  final void Function(Square square) onTapMarkSquare;
  final void Function(Square square) onTapEditSquare;
  final void Function(Square from, Square? to) onDragEditPiece;

  @override
  State<ChessBoardWidget> createState() => _ChessBoardWidgetState();
}

class _ChessBoardWidgetState extends State<ChessBoardWidget> {
  Square? _arrowStart;
  Square? _arrowHover;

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

  void _handleTapUp(TapUpDetails details, double boardSize) {
    final sq = _offsetToSquare(details.localPosition, boardSize);
    if (sq == null) return;

    switch (widget.toolMode) {
      case ToolMode.move:
        widget.onTapMoveSquare(sq);
      case ToolMode.mark:
        widget.onTapMarkSquare(sq);
      case ToolMode.edit:
        widget.onTapEditSquare(sq);
      case ToolMode.arrow:
        // Arrows are created by dragging from one square to another.
        break;
    }
  }

  void _handlePanStart(DragStartDetails details, double boardSize) {
    final sq = _offsetToSquare(details.localPosition, boardSize);
    if (sq == null) return;

    if (widget.toolMode == ToolMode.arrow) {
      setState(() {
        _arrowStart = sq;
        _arrowHover = sq;
      });
      return;
    }

    if (widget.toolMode == ToolMode.move && !widget.isViewingHistory) {
      final piece = widget.snapshot.board.pieceAt(sq);
      if (piece != null) {
        widget.onTapMoveSquare(sq);
        setState(() {
          _dragOrigin = sq;
          _dragPiece = piece;
          _dragPosition = details.localPosition;
        });
      }
      return;
    }

    if (widget.toolMode == ToolMode.edit) {
      final piece = widget.snapshot.board.pieceAt(sq);
      if (piece != null) {
        setState(() {
          _dragOrigin = sq;
          _dragPiece = piece;
          _dragPosition = details.localPosition;
        });
      }
    }
  }

  void _handlePanUpdate(DragUpdateDetails details, double boardSize) {
    if (widget.toolMode == ToolMode.arrow && _arrowStart != null) {
      final hover = _offsetToSquare(details.localPosition, boardSize);
      if (hover != null && hover != _arrowHover) {
        setState(() => _arrowHover = hover);
      }
      return;
    }

    if (_dragOrigin != null) {
      setState(() => _dragPosition = details.localPosition);
    }
  }

  void _handlePanEnd(DragEndDetails details, double boardSize) {
    if (widget.toolMode == ToolMode.arrow) {
      final start = _arrowStart;
      final end = _arrowHover;
      setState(() {
        _arrowStart = null;
        _arrowHover = null;
      });
      if (start != null && end != null && start != end) {
        widget.onDrawArrow(start, end);
      }
      return;
    }

    if (_dragOrigin != null) {
      final origin = _dragOrigin!;
      final dropPos = _dragPosition;
      setState(() {
        _dragOrigin = null;
        _dragPiece = null;
        _dragPosition = null;
      });

      final target = dropPos != null ? _offsetToSquare(dropPos, boardSize) : null;
      if (widget.toolMode == ToolMode.move) {
        if (target != null && target != origin) {
          widget.onDragMove(origin, target);
        }
      } else if (widget.toolMode == ToolMode.edit) {
        if (target != origin) {
          widget.onDragEditPiece(origin, target);
        }
      }
    }
  }

  void _handlePanCancel() {
    setState(() {
      _arrowStart = null;
      _arrowHover = null;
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

          final previewArrow = (_arrowStart != null &&
                  _arrowHover != null &&
                  _arrowStart != _arrowHover)
              ? BoardArrow(
                  from: _arrowStart!,
                  to: _arrowHover!,
                  color: widget.activeArrowColor,
                )
              : null;

          return ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _handleTapUp(d, boardSize),
              onPanStart: (d) => _handlePanStart(d, boardSize),
              onPanUpdate: (d) => _handlePanUpdate(d, boardSize),
              onPanEnd: (d) => _handlePanEnd(d, boardSize),
              onPanCancel: _handlePanCancel,
              child: SizedBox(
                width: boardSize,
                height: boardSize,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Layer 1: 8x8 board squares + coordinates + highlights.
                    _buildSquaresGrid(sqSize, checkedKingSquare),

                    // Layer 2: Translucent red/green square fills underneath pieces.
                    IgnorePointer(
                      child: CustomPaint(
                        size: Size.square(boardSize),
                        painter: SquareFillPainter(
                          marks: widget.annotations.marks,
                          orientation: widget.orientation,
                        ),
                      ),
                    ),

                    // Layer 3: Chess pieces.
                    _buildPiecesLayer(sqSize),

                    // Layer 4: Legal move hints (dots & capture rings).
                    if (widget.showLegalMoveHints &&
                        widget.legalDestinations.isNotEmpty)
                      _buildMoveHintsLayer(sqSize),

                    // Layer 5: Symbols (×, ○) and non-overlapping arrows on top.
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

                    // Layer 6: Floating dragged piece under the user's finger.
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

            final coordColor =
                isLight ? AppTheme.darkSquare : AppTheme.lightSquare;

            return Container(
              width: sqSize,
              height: sqSize,
              decoration: BoxDecoration(
                color: bg,
                gradient: isCheckedKing
                    ? const RadialGradient(
                        colors: [
                          Color(0xFFE53935),
                          Color(0xBBCC0000),
                          Color(0x00CC0000),
                        ],
                        stops: [0.0, 0.55, 1.0],
                      )
                    : null,
              ),
              child: Stack(
                children: [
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

  Widget _buildPiecesLayer(double sqSize) {
    final children = <Widget>[];
    for (final (square, piece) in widget.snapshot.board.pieces) {
      if (square == _dragOrigin) continue;

      final rect = squareRect(square, sqSize, widget.orientation);
      children.add(
        Positioned(
          left: rect.left,
          top: rect.top,
          width: sqSize,
          height: sqSize,
          child: Padding(
            padding: EdgeInsets.all(sqSize * 0.05),
            child: ChessPieceWidget(
              piece: piece,
              pack: widget.piecePack,
            ),
          ),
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
