import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/piece_pack.dart';
import '../../../../domain/models/session_snapshot.dart';
import '../../../../domain/models/trainer_mode.dart';
import '../../../core/pieces/piece_widget.dart';
import '../../../core/theme/app_theme.dart';
import '../view_models/trainer_view_model.dart';
import 'widgets/chess_board_widget.dart';
import 'widgets/history_bar.dart';
import 'widgets/lan_session_sheet.dart';
import 'widgets/tool_panel.dart';

/// Main screen for the Chess Trainer app supporting both Match and Practice modes.
class TrainerScreen extends StatefulWidget {
  const TrainerScreen({super.key, required this.viewModel});

  final TrainerViewModel viewModel;

  @override
  State<TrainerScreen> createState() => _TrainerScreenState();
}

class _TrainerScreenState extends State<TrainerScreen> {
  TrainerViewModel get vm => widget.viewModel;
  bool _isTouchingBoard = false;

  Future<void> _handleTapMove(Square square) async {
    final (outcome, from, to) = vm.tapSquareForMove(square);
    if (outcome == MoveAttemptOutcome.needsPromotion &&
        from != null &&
        to != null) {
      await _promptAndExecutePromotion(from, to);
    } else if (outcome == MoveAttemptOutcome.blockedByHistoryView) {
      _showHistoryHintSnackBar();
    }
  }

  Future<void> _handleDragMove(Square from, Square to) async {
    final outcome = vm.tryMove(from, to);
    if (outcome == MoveAttemptOutcome.needsPromotion) {
      await _promptAndExecutePromotion(from, to);
    } else if (outcome == MoveAttemptOutcome.blockedByHistoryView) {
      _showHistoryHintSnackBar();
    }
  }

  Future<void> _promptAndExecutePromotion(Square from, Square to) async {
    final side = vm.currentSnapshot.board.pieceAt(from)?.color ?? Side.white;
    final chosen = await showDialog<Role>(
      context: context,
      builder: (context) {
        const roles = [Role.queen, Role.rook, Role.bishop, Role.knight];
        return AlertDialog(
          backgroundColor: AppTheme.surfaceBg,
          title: const Text('Превращение пешки', style: TextStyle(fontSize: 16)),
          content: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final role in roles)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => Navigator.of(context).pop(role),
                  child: Container(
                    width: 56,
                    height: 56,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceElevated,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: ChessPieceWidget(
                      piece: Piece(color: side, role: role),
                      pack: vm.piecePack,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );

    if (chosen != null) {
      vm.tryMove(from, to, promotion: chosen);
    }
  }

  void _showHistoryHintSnackBar() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'Вы просматриваете прошлый ход. Нажмите «Вернуться» или «Продолжить отсюда».',
          ),
          duration: Duration(seconds: 2),
        ),
      );
  }

  void _openLanSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => LanSessionSheet(viewModel: vm),
    );
  }

  void _openSettingsSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surfaceBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (context) {
        return ListenableBuilder(
          listenable: vm,
          builder: (context, _) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Настройки занятия',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Набор фигур',
                      style: TextStyle(fontSize: 13, color: Colors.white70),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (final pack in PiecePack.builtInPacks) ...[
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => vm.setPiecePack(pack),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                  horizontal: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: vm.piecePack.id == pack.id
                                      ? AppTheme.accent.withValues(alpha: 0.22)
                                      : AppTheme.surfaceElevated,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: vm.piecePack.id == pack.id
                                        ? AppTheme.accent
                                        : Colors.white12,
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    SizedBox(
                                      width: 28,
                                      height: 28,
                                      child: ChessPieceWidget(
                                        piece: Piece.whiteKnight,
                                        pack: pack,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        pack.name,
                                        style: const TextStyle(fontSize: 12),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (pack != PiecePack.builtInPacks.last)
                            const SizedBox(width: 8),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Поддерживаются кастомные наборы .svg и .png формата wK..bP (импорт с телефона добавим в следующем этапе).',
                      style: TextStyle(fontSize: 11, color: Colors.white54),
                    ),
                    const Divider(height: 24, color: Colors.white12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Разрешить ученику рисовать стрелки'),
                      subtitle: const Text(
                        'Ученик сможет показывать свои идеи стрелками на доске',
                        style: TextStyle(fontSize: 12, color: Colors.white54),
                      ),
                      value: vm.studentArrowsEnabled,
                      onChanged: (_) => vm.toggleStudentArrowsEnabled(),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          vm.restartCurrentSession();
                          Navigator.of(context).pop();
                        },
                        icon: const Icon(Icons.refresh_rounded),
                        label: Text(
                          vm.sessionMode == SessionMode.match
                              ? 'Начать новую партию'
                              : 'Сбросить практику',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: vm,
      builder: (context, _) {
        final snap = vm.currentSnapshot;
        return Scaffold(
          appBar: AppBar(
            titleSpacing: 12,
            title: SegmentedButton<SessionMode>(
              showSelectedIcon: false,
              style: ButtonStyle(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: WidgetStateProperty.all(
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
              segments: const [
                ButtonSegment(
                  value: SessionMode.match,
                  icon: Icon(Icons.sports_esports_rounded, size: 16),
                  label: Text('Партия'),
                ),
                ButtonSegment(
                  value: SessionMode.practice,
                  icon: Icon(Icons.school_rounded, size: 16),
                  label: Text('Практика'),
                ),
              ],
              selected: {vm.sessionMode},
              onSelectionChanged: (set) => vm.switchSessionMode(set.first),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 2),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: _openLanSheet,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: vm.isServerRunning
                          ? AppTheme.accent.withValues(alpha: 0.22)
                          : AppTheme.surfaceElevated,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: vm.isServerRunning
                            ? AppTheme.accent
                            : Colors.white12,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.wifi_tethering_rounded,
                          size: 18,
                          color: vm.isServerRunning
                              ? AppTheme.accent
                              : Colors.white70,
                        ),
                        if (vm.isServerRunning) ...[
                          const SizedBox(width: 4),
                          Text(
                            '${vm.connectedStudentsCount}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Настройки',
                icon: const Icon(Icons.tune_rounded),
                onPressed: _openSettingsSheet,
              ),
            ],
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              physics: _isTouchingBoard
                  ? const NeverScrollableScrollPhysics()
                  : const ClampingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 540),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildStatusBar(snap),
                      const SizedBox(height: 8),
                      ChessBoardWidget(
                        snapshot: snap,
                        orientation: vm.boardOrientation,
                        toolMode: vm.toolMode,
                        annotations: vm.annotations,
                        activeArrowColor: vm.activeArrowColor,
                        piecePack: vm.piecePack,
                        selectedSquare: vm.selectedSquare,
                        legalDestinations: vm.legalDestinations,
                        showLegalMoveHints: vm.showLegalMoveHints,
                        isViewingHistory: vm.isViewingHistory,
                        onTapMoveSquare: _handleTapMove,
                        onDragMove: _handleDragMove,
                        onDrawArrow: vm.toggleArrow,
                        onTapMarkSquare: vm.toggleMark,
                        onTapEditSquare: vm.applyEditorTap,
                        onDragEditPiece: vm.movePieceFreely,
                        onBoardInteractionChanged: (active) {
                          if (_isTouchingBoard != active) {
                            setState(() => _isTouchingBoard = active);
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                      HistoryBar(
                        history: vm.history,
                        viewIndex: vm.viewIndex,
                        isViewingHistory: vm.isViewingHistory,
                        canStepBack: vm.canStepBack,
                        canStepForward: vm.canStepForward,
                        canUndo: vm.canUndo,
                        onGoToFirst: vm.goToFirst,
                        onStepBack: vm.stepBack,
                        onStepForward: vm.stepForward,
                        onGoToLatest: vm.goToLatest,
                        onJumpToIndex: vm.jumpToIndex,
                        onUndoLastMove: vm.undoLastMove,
                        onContinueFromViewed: vm.continueFromViewedPosition,
                      ),
                      const SizedBox(height: 10),
                      ToolPanel(
                        sessionMode: vm.sessionMode,
                        toolMode: vm.toolMode,
                        activeArrowColor: vm.activeArrowColor,
                        activeMarkType: vm.activeMarkType,
                        selectedEditorPiece: vm.selectedEditorPiece,
                        currentTurn: snap.turn,
                        hasAnnotations: !vm.annotations.isEmpty,
                        showLegalMoveHints: vm.showLegalMoveHints,
                        studentArrowsEnabled: vm.studentArrowsEnabled,
                        piecePack: vm.piecePack,
                        onSelectToolMode: vm.setToolMode,
                        onSelectArrowColor: vm.setActiveArrowColor,
                        onSelectMarkType: vm.setActiveMarkType,
                        onSelectEditorPiece: vm.selectEditorPiece,
                        onSetPracticeTurn: vm.setPracticeTurn,
                        onClearBoard: vm.clearPracticeBoard,
                        onFillStandardBoard: vm.fillStandardPracticeBoard,
                        onClearAnnotations: vm.clearAllAnnotations,
                        onFlipBoard: vm.flipBoard,
                        onToggleHints: vm.toggleLegalMoveHints,
                        onToggleStudentArrows: vm.toggleStudentArrowsEnabled,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildStatusBar(SessionSnapshot snap) {
    final List<InlineSpan> statusSpans;

    if (snap.isCheckmate) {
      final winner = snap.turn == Side.white ? 'Чёрные' : 'Белые';
      statusSpans = [
        const TextSpan(
          text: 'Мат!',
          style: TextStyle(
            color: Color(0xFFFF5252),
            fontWeight: FontWeight.w800,
          ),
        ),
        TextSpan(text: ' Победили $winner'),
      ];
    } else if (snap.isStalemate) {
      statusSpans = const [
        TextSpan(
          text: 'Пат',
          style: TextStyle(
            color: Color(0xFF90CAF9),
            fontWeight: FontWeight.w700,
          ),
        ),
        TextSpan(text: ' — ничья'),
      ];
    } else if (snap.isCheck) {
      final side = snap.turn == Side.white ? 'ход белых' : 'ход чёрных';
      statusSpans = [
        const TextSpan(
          text: 'Шах',
          style: TextStyle(
            color: Color(0xFFFFCA28),
            fontWeight: FontWeight.w800,
          ),
        ),
        TextSpan(text: ' — $side'),
      ];
    } else if (vm.sessionMode == SessionMode.practice &&
        snap.board.occupied.isEmpty) {
      statusSpans = const [
        TextSpan(text: 'Практика: выберите фигуру ниже и поставьте на доску'),
      ];
    } else {
      final side = snap.turn == Side.white ? 'Ход белых' : 'Ход чёрных';
      if (vm.sessionMode == SessionMode.practice && !snap.hasFullRules) {
        statusSpans = [TextSpan(text: '$side • Учебный режим фигур')];
      } else {
        statusSpans = [TextSpan(text: side)];
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: snap.turn == Side.white ? Colors.white : const Color(0xFF222222),
              border: Border.all(color: Colors.white54, width: 1.5),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
                children: statusSpans,
              ),
            ),
          ),
          if (!vm.annotations.isEmpty)
            GestureDetector(
              onTap: vm.clearAllAnnotations,
              child: const Padding(
                padding: EdgeInsets.only(left: 8),
                child: Icon(
                  Icons.layers_clear_rounded,
                  size: 18,
                  color: Colors.white60,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
