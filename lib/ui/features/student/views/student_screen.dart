import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/board_annotations.dart';
import '../../../../domain/models/trainer_mode.dart';
import '../../../core/pieces/piece_widget.dart';
import '../../../core/theme/app_theme.dart';
import '../../trainer/views/widgets/chess_board_widget.dart';
import '../view_models/student_view_model.dart';

/// Native 120 FPS Android Student Screen connected over local WebSocket
/// to the Trainer's phone.
class StudentScreen extends StatefulWidget {
  const StudentScreen({super.key, required this.hostAddress});

  final String hostAddress;

  @override
  State<StudentScreen> createState() => _StudentScreenState();
}

class _StudentScreenState extends State<StudentScreen> {
  late final StudentViewModel vm;
  bool _isTouchingBoard = false;

  @override
  void initState() {
    super.initState();
    vm = StudentViewModel(hostAddress: widget.hostAddress)..connect();
  }

  @override
  void dispose() {
    vm.dispose();
    super.dispose();
  }

  Future<void> _handleTapMove(Square square) async {
    final (needsPromo, from, to) = vm.tapSquareForMove(square);
    if (needsPromo && from != null && to != null) {
      await _promptPromotion(from, to);
    }
  }

  Future<void> _handleDragMove(Square from, Square to) async {
    if (vm.isPromotionMove(from, to)) {
      await _promptPromotion(from, to);
    } else {
      vm.sendMove(from, to);
    }
  }

  Future<void> _promptPromotion(Square from, Square to) async {
    final side = vm.snapshot.board.pieceAt(from)?.color ?? Side.white;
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
      vm.sendMove(from, to, promotion: chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: vm,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Режим ученика',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: _ConnectionBadge(state: vm.connectionState),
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
                      _buildStatusBar(),
                      if (vm.isViewingHistory) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.amber.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: Colors.amber.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.history_rounded,
                                  size: 16, color: Colors.amber),
                              const SizedBox(width: 6),
                              Text(
                                'Тренер показывает ход ${vm.viewIndex} из ${vm.totalSteps - 1}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.amber,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      ChessBoardWidget(
                        snapshot: vm.snapshot,
                        orientation: vm.orientation,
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
                        onDrawArrow: vm.sendArrow,
                        onTapMarkSquare: (_) {},
                        onTapEditSquare: (_) {},
                        onDragEditPiece: (_, _) {},
                        onBoardInteractionChanged: (active) {
                          if (_isTouchingBoard != active) {
                            setState(() => _isTouchingBoard = active);
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                      _buildControlsPanel(),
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

  Widget _buildStatusBar() {
    final snap = vm.snapshot;
    final List<InlineSpan> spans;

    if (vm.connectionState != StudentConnectionState.connected &&
        snap.board.occupied.isEmpty) {
      spans = [
        TextSpan(text: vm.errorMessage ?? 'Подключение к доске тренера...'),
      ];
    } else if (vm.isCheckmate) {
      final winner = snap.turn == Side.white ? 'Чёрные' : 'Белые';
      spans = [
        const TextSpan(
          text: 'Мат!',
          style: TextStyle(color: Color(0xFFFF5252), fontWeight: FontWeight.w800),
        ),
        TextSpan(text: ' Победили $winner'),
      ];
    } else if (vm.isStalemate) {
      spans = const [
        TextSpan(
          text: 'Пат',
          style: TextStyle(color: Color(0xFF90CAF9), fontWeight: FontWeight.w700),
        ),
        TextSpan(text: ' — ничья'),
      ];
    } else if (vm.isCheck) {
      final side = snap.turn == Side.white ? 'ход белых' : 'ход чёрных';
      spans = [
        const TextSpan(
          text: 'Шах',
          style: TextStyle(color: Color(0xFFFFCA28), fontWeight: FontWeight.w800),
        ),
        TextSpan(text: ' — $side'),
      ];
    } else if (vm.sessionMode == SessionMode.practice &&
        snap.board.occupied.isEmpty) {
      spans = const [TextSpan(text: 'Практика: тренер расставляет фигуры...')];
    } else {
      spans = [
        TextSpan(text: snap.turn == Side.white ? 'Ход белых' : 'Ход чёрных'),
      ];
    }

    final roleText = switch (vm.studentSide) {
      StudentSide.white => 'Вы: Белые',
      StudentSide.black => 'Вы: Чёрные',
      StudentSide.both => 'Практика',
    };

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
              color: snap.turn == Side.white
                  ? Colors.white
                  : const Color(0xFF222222),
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
                children: spans,
              ),
            ),
          ),
          Text(
            roleText,
            style: const TextStyle(fontSize: 11, color: Colors.white60),
          ),
        ],
      ),
    );
  }

  Widget _buildControlsPanel() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: _StudentTabButton(
                  icon: Icons.open_with_rounded,
                  label: 'Ход',
                  selected: vm.toolMode == ToolMode.move,
                  enabled: true,
                  onTap: () => vm.setToolMode(ToolMode.move),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _StudentTabButton(
                  icon: vm.studentArrowsEnabled
                      ? Icons.north_east_rounded
                      : Icons.lock_outline_rounded,
                  label: vm.studentArrowsEnabled ? 'Стрелки' : 'Стрелки (выкл)',
                  selected: vm.toolMode == ToolMode.arrow,
                  enabled: vm.studentArrowsEnabled,
                  onTap: () => vm.setToolMode(ToolMode.arrow),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: vm.flipBoard,
                child: Container(
                  height: 36,
                  width: 40,
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceElevated,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.swap_vert_rounded,
                    size: 20,
                    color: Colors.white70,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (vm.toolMode == ToolMode.arrow) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final color in ArrowColor.values)
                  GestureDetector(
                    onTap: () => vm.setActiveArrowColor(color),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: color.color,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: vm.activeArrowColor == color
                              ? Colors.white
                              : Colors.white24,
                          width: vm.activeArrowColor == color ? 3 : 1.5,
                        ),
                      ),
                      child: vm.activeArrowColor == color
                          ? const Icon(Icons.check_rounded,
                              size: 18, color: Colors.white)
                          : null,
                    ),
                  ),
                IconButton(
                  tooltip: 'Убрать мои стрелки',
                  onPressed: vm.hasStudentArrows ? vm.clearMyArrows : null,
                  icon: const Icon(Icons.delete_sweep_rounded),
                  color: vm.hasStudentArrows ? Colors.redAccent : Colors.white24,
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Проведите от клетки к клетке, чтобы показать свою идею тренеру.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: Colors.white54),
            ),
          ] else ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (vm.hasStudentArrows)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: OutlinedButton.icon(
                      onPressed: vm.clearMyArrows,
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: Colors.white70,
                      ),
                      icon: const Icon(Icons.layers_clear_rounded, size: 15),
                      label: const Text(
                        'Убрать мои стрелки',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                Flexible(
                  child: Text(
                    vm.isViewingHistory
                        ? 'Идёт разбор прошлого хода тренером'
                        : 'Нажмите или перетащите фигуру для хода',
                    style: const TextStyle(fontSize: 11.5, color: Colors.white54),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _StudentTabButton extends StatelessWidget {
  const _StudentTabButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: enabled ? onTap : null,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.42,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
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
                size: 16,
                color: selected ? AppTheme.accent : Colors.white70,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? Colors.white : Colors.white70,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConnectionBadge extends StatelessWidget {
  const _ConnectionBadge({required this.state});

  final StudentConnectionState state;

  @override
  Widget build(BuildContext context) {
    final (color, text) = switch (state) {
      StudentConnectionState.connected => (const Color(0xFF22C55E), 'В сети'),
      StudentConnectionState.connecting => (Colors.amber, 'Подключение...'),
      StudentConnectionState.reconnecting => (Colors.orangeAccent, 'Повтор...'),
      StudentConnectionState.disconnected => (Colors.redAccent, 'Отключено'),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
