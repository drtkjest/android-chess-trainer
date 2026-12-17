import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/board_annotations.dart';
import '../../../../../domain/models/piece_pack.dart';
import '../../../../../domain/models/trainer_mode.dart';
import '../../../../core/pieces/piece_widget.dart';
import '../../../../core/theme/app_theme.dart';

/// Collapsible trainer toolbar providing mode tabs (Move, Arrows, Marks, Practice Editor)
/// and contextual palettes underneath.
class ToolPanel extends StatefulWidget {
  const ToolPanel({
    super.key,
    required this.sessionMode,
    required this.toolMode,
    required this.activeArrowColor,
    required this.activeMarkType,
    required this.selectedEditorPiece,
    required this.currentTurn,
    required this.hasAnnotations,
    required this.showLegalMoveHints,
    required this.studentArrowsEnabled,
    required this.piecePack,
    required this.onSelectToolMode,
    required this.onSelectArrowColor,
    required this.onSelectMarkType,
    required this.onSelectEditorPiece,
    required this.onSetPracticeTurn,
    required this.onClearBoard,
    required this.onFillStandardBoard,
    required this.onClearAnnotations,
    required this.onFlipBoard,
    required this.onToggleHints,
    required this.onToggleStudentArrows,
  });

  final SessionMode sessionMode;
  final ToolMode toolMode;
  final ArrowColor activeArrowColor;
  final SquareMarkType activeMarkType;
  final Piece? selectedEditorPiece;
  final Side currentTurn;
  final bool hasAnnotations;
  final bool showLegalMoveHints;
  final bool studentArrowsEnabled;
  final PiecePack piecePack;

  final void Function(ToolMode mode) onSelectToolMode;
  final void Function(ArrowColor color) onSelectArrowColor;
  final void Function(SquareMarkType type) onSelectMarkType;
  final void Function(Piece? piece) onSelectEditorPiece;
  final void Function(Side side) onSetPracticeTurn;
  final VoidCallback onClearBoard;
  final VoidCallback onFillStandardBoard;
  final VoidCallback onClearAnnotations;
  final VoidCallback onFlipBoard;
  final VoidCallback onToggleHints;
  final VoidCallback onToggleStudentArrows;

  @override
  State<ToolPanel> createState() => _ToolPanelState();
}

class _ToolPanelState extends State<ToolPanel> {
  bool _collapsed = false;

  void _onTapTab(ToolMode mode) {
    if (widget.toolMode == mode && _collapsed) {
      setState(() => _collapsed = false);
      return;
    }
    widget.onSelectToolMode(mode);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildToolTabs(),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 180),
            crossFadeState: _collapsed
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: switch (widget.toolMode) {
                ToolMode.move => _buildMoveControls(),
                ToolMode.arrow => _buildArrowPalette(),
                ToolMode.mark => _buildMarkPalette(),
                ToolMode.edit => _buildPracticeEditorPalette(),
              },
            ),
            secondChild: const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildToolTabs() {
    final tabs = <(ToolMode, IconData, String)>[
      (ToolMode.move, Icons.open_with_rounded, 'Ход'),
      (ToolMode.arrow, Icons.north_east_rounded, 'Стрелки'),
      (ToolMode.mark, Icons.draw_rounded, 'Отметки'),
      if (widget.sessionMode == SessionMode.practice)
        (ToolMode.edit, Icons.grid_view_rounded, 'Фигуры'),
    ];

    return Row(
      children: [
        for (int i = 0; i < tabs.length; i++) ...[
          if (i > 0) const SizedBox(width: 5),
          Expanded(
            child: _ToolTabButton(
              icon: tabs[i].$2,
              label: tabs[i].$3,
              selected: widget.toolMode == tabs[i].$1,
              onTap: () => _onTapTab(tabs[i].$1),
            ),
          ),
        ],
        const SizedBox(width: 4),
        InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _collapsed = !_collapsed),
          child: Tooltip(
            message: _collapsed ? 'Развернуть панель' : 'Свернуть панель',
            child: Container(
              height: 36,
              width: 34,
              decoration: BoxDecoration(
                color: AppTheme.surfaceElevated,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                _collapsed
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
                size: 20,
                color: Colors.white70,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMoveControls() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: [
        _ActionChipButton(
          icon: Icons.swap_vert_rounded,
          label: 'Перевернуть',
          onTap: widget.onFlipBoard,
        ),
        _ActionChipButton(
          icon: widget.showLegalMoveHints
              ? Icons.visibility_rounded
              : Icons.visibility_off_rounded,
          label: 'Подсказки',
          active: widget.showLegalMoveHints,
          onTap: widget.onToggleHints,
        ),
        _ActionChipButton(
          icon: widget.studentArrowsEnabled
              ? Icons.edit_rounded
              : Icons.edit_off_rounded,
          label: 'Стрелки ученика',
          active: widget.studentArrowsEnabled,
          onTap: widget.onToggleStudentArrows,
        ),
        if (widget.hasAnnotations)
          _ActionChipButton(
            icon: Icons.layers_clear_rounded,
            label: 'Очистить пометки',
            onTap: widget.onClearAnnotations,
          ),
      ],
    );
  }

  Widget _buildArrowPalette() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (final color in ArrowColor.values)
              GestureDetector(
                onTap: () => widget.onSelectArrowColor(color),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: color.color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: widget.activeArrowColor == color
                          ? Colors.white
                          : Colors.white24,
                      width: widget.activeArrowColor == color ? 3 : 1.5,
                    ),
                    boxShadow: widget.activeArrowColor == color
                        ? [
                            BoxShadow(
                              color: color.color.withValues(alpha: 0.55),
                              blurRadius: 10,
                            ),
                          ]
                        : null,
                  ),
                  child: widget.activeArrowColor == color
                      ? const Icon(Icons.check_rounded,
                          size: 19, color: Colors.white)
                      : null,
                ),
              ),
            IconButton(
              tooltip: 'Очистить стрелки и отметки',
              onPressed: widget.hasAnnotations ? widget.onClearAnnotations : null,
              icon: const Icon(Icons.delete_sweep_rounded),
              color: widget.hasAnnotations ? Colors.redAccent : Colors.white24,
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Проведите от клетки к клетке. Для коня стрелка рисуется буквой «Г» по траектории пальца.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: Colors.white54),
        ),
      ],
    );
  }

  Widget _buildMarkPalette() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: _MarkButton(
                label: 'Крестик',
                selected: widget.activeMarkType == SquareMarkType.cross,
                preview: const Icon(Icons.close_rounded,
                    color: Color(0xFF9AA3AF), size: 20),
                onTap: () => widget.onSelectMarkType(SquareMarkType.cross),
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: _MarkButton(
                label: 'Нолик',
                selected: widget.activeMarkType == SquareMarkType.circle,
                preview: const Icon(Icons.circle_outlined,
                    color: Color(0xFF9AA3AF), size: 19),
                onTap: () => widget.onSelectMarkType(SquareMarkType.circle),
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: _MarkButton(
                label: 'Зелёная',
                selected: widget.activeMarkType == SquareMarkType.greenFill,
                preview: _colorSwatch(const Color(0xCC1CE88A)),
                onTap: () => widget.onSelectMarkType(SquareMarkType.greenFill),
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: _MarkButton(
                label: 'Красная',
                selected: widget.activeMarkType == SquareMarkType.redFill,
                preview: _colorSwatch(const Color(0xCCEF4444)),
                onTap: () => widget.onSelectMarkType(SquareMarkType.redFill),
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: _MarkButton(
                label: 'Синяя',
                selected: widget.activeMarkType == SquareMarkType.blueFill,
                preview: _colorSwatch(const Color(0xCC3B82F6)),
                onTap: () => widget.onSelectMarkType(SquareMarkType.blueFill),
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: _MarkButton(
                label: 'Фиол.',
                selected: widget.activeMarkType == SquareMarkType.purpleFill,
                preview: _colorSwatch(const Color(0xCCA855F7)),
                onTap: () => widget.onSelectMarkType(SquareMarkType.purpleFill),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Нажмите на клетку, чтобы поставить/снять отметку. Заливку можно сочетать с × и ○.',
                style: TextStyle(fontSize: 11, color: Colors.white54),
              ),
            ),
            if (widget.hasAnnotations)
              IconButton(
                tooltip: 'Очистить пометки',
                onPressed: widget.onClearAnnotations,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.delete_sweep_rounded, size: 20),
                color: Colors.redAccent,
              ),
          ],
        ),
      ],
    );
  }

  Widget _colorSwatch(Color color) {
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.white54),
      ),
    );
  }

  Widget _buildPracticeEditorPalette() {
    const whitePieces = [
      Piece.whiteKing,
      Piece.whiteQueen,
      Piece.whiteRook,
      Piece.whiteBishop,
      Piece.whiteKnight,
      Piece.whitePawn,
    ];
    const blackPieces = [
      Piece.blackKing,
      Piece.blackQueen,
      Piece.blackRook,
      Piece.blackBishop,
      Piece.blackKnight,
      Piece.blackPawn,
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildPieceRow(whitePieces),
        const SizedBox(height: 6),
        _buildPieceRow(blackPieces),
        const SizedBox(height: 8),
        Row(
          children: [
            _ActionChipButton(
              icon: Icons.cleaning_services_rounded,
              label: 'Ластик',
              active: widget.selectedEditorPiece == null,
              onTap: () => widget.onSelectEditorPiece(null),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: SegmentedButton<Side>(
                showSelectedIcon: false,
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: WidgetStateProperty.all(
                    const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
                segments: const [
                  ButtonSegment(value: Side.white, label: Text('Ход белых')),
                  ButtonSegment(value: Side.black, label: Text('Ход чёрных')),
                ],
                selected: {widget.currentTurn},
                onSelectionChanged: (set) => widget.onSetPracticeTurn(set.first),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            TextButton.icon(
              onPressed: widget.onClearBoard,
              icon: const Icon(Icons.delete_outline_rounded, size: 16),
              label: const Text('Очистить поле', style: TextStyle(fontSize: 12)),
              style: TextButton.styleFrom(
                foregroundColor: Colors.redAccent,
                visualDensity: VisualDensity.compact,
              ),
            ),
            TextButton.icon(
              onPressed: widget.onFillStandardBoard,
              icon: const Icon(Icons.restart_alt_rounded, size: 16),
              label: const Text('Начальная позиция', style: TextStyle(fontSize: 12)),
              style: TextButton.styleFrom(
                foregroundColor: Colors.white70,
                visualDensity: VisualDensity.compact,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPieceRow(List<Piece> pieces) {
    return Row(
      children: [
        for (final piece in pieces)
          Expanded(
            child: GestureDetector(
              onTap: () => widget.onSelectEditorPiece(piece),
              child: Container(
                height: 44,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: widget.selectedEditorPiece == piece
                      ? AppTheme.accent.withValues(alpha: 0.28)
                      : AppTheme.surfaceElevated,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: widget.selectedEditorPiece == piece
                        ? AppTheme.accent
                        : Colors.transparent,
                    width: 1.8,
                  ),
                ),
                child: ChessPieceWidget(piece: piece, pack: widget.piecePack),
              ),
            ),
          ),
      ],
    );
  }
}

class _ToolTabButton extends StatelessWidget {
  const _ToolTabButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 5),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.accent.withValues(alpha: 0.24)
              : AppTheme.surfaceElevated,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppTheme.accent : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected ? AppTheme.accent : Colors.white70,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? Colors.white : Colors.white70,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MarkButton extends StatelessWidget {
  const _MarkButton({
    required this.label,
    required this.selected,
    required this.preview,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Widget preview;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.accent.withValues(alpha: 0.24)
              : AppTheme.surfaceElevated,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppTheme.accent : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(height: 20, child: Center(child: preview)),
            const SizedBox(height: 2),
            Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? Colors.white : Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionChipButton extends StatelessWidget {
  const _ActionChipButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: active
              ? AppTheme.accent.withValues(alpha: 0.22)
              : AppTheme.surfaceElevated,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active ? AppTheme.accent : Colors.white12,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: active ? AppTheme.accent : Colors.white70,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: active ? Colors.white : Colors.white70,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
