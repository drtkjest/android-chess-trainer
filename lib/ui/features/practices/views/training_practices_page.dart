import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/piece_pack.dart';
import '../../../../domain/models/training_practice.dart';
import '../../../core/pieces/piece_widget.dart';
import '../../../core/theme/app_theme.dart';
import '../../trainer/view_models/trainer_view_model.dart';

/// Dedicated "Учебные практики" page showing two clear sections on one screen:
/// 1. Маты (Checkmates)
/// 2. Задачи (Puzzles)
///
/// Includes built-in drills, user-saved positions, miniature board previews,
/// and a button to save the current board right into either category.
class TrainingPracticesPage extends StatelessWidget {
  const TrainingPracticesPage({
    super.key,
    required this.viewModel,
    required this.onSaveCurrentRequested,
  });

  final TrainerViewModel viewModel;
  final VoidCallback onSaveCurrentRequested;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final checkmates = viewModel.practicesByCategory(TrainingCategory.checkmates);
        final puzzles = viewModel.practicesByCategory(TrainingCategory.puzzles);

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Учебные практики',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: FilledButton.tonalIcon(
                  onPressed: onSaveCurrentRequested,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.accent.withValues(alpha: 0.22),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 34),
                  ),
                  icon: const Icon(Icons.bookmark_add_rounded, size: 17),
                  label: const Text(
                    'Сохранить доску',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
              children: [
                _SectionHeader(
                  icon: Icons.workspace_premium_rounded,
                  iconColor: const Color(0xFFFF5252),
                  title: 'Маты',
                  count: checkmates.length,
                ),
                const SizedBox(height: 8),
                for (final item in checkmates) ...[
                  _PracticeCard(
                    practice: item,
                    piecePack: viewModel.piecePack,
                    onTap: () {
                      viewModel.loadTrainingPractice(item);
                      Navigator.of(context).pop();
                    },
                    onDelete: item.isBuiltIn
                        ? null
                        : () => viewModel.deleteSavedPractice(item.id),
                  ),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 14),
                _SectionHeader(
                  icon: Icons.extension_rounded,
                  iconColor: const Color(0xFF3B82F6),
                  title: 'Задачи',
                  count: puzzles.length,
                ),
                const SizedBox(height: 8),
                for (final item in puzzles) ...[
                  _PracticeCard(
                    practice: item,
                    piecePack: viewModel.piecePack,
                    onTap: () {
                      viewModel.loadTrainingPractice(item);
                      Navigator.of(context).pop();
                    },
                    onDelete: item.isBuiltIn
                        ? null
                        : () => viewModel.deleteSavedPractice(item.id),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.count,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 18, color: iconColor),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: AppTheme.surfaceElevated,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '$count',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Colors.white70,
            ),
          ),
        ),
      ],
    );
  }
}

class _PracticeCard extends StatelessWidget {
  const _PracticeCard({
    required this.practice,
    required this.piecePack,
    required this.onTap,
    this.onDelete,
  });

  final TrainingPractice practice;
  final PiecePack piecePack;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppTheme.surfaceBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white10),
        ),
        child: Row(
          children: [
            _MiniBoardPreview(board: practice.board, piecePack: piecePack),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          practice.title,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (!practice.isBuiltIn)
                        Container(
                          margin: const EdgeInsets.only(left: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.accent.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'Своя',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.accent,
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (practice.description.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      practice.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.white60,
                        height: 1.3,
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: practice.turn == Side.white
                              ? Colors.white
                              : const Color(0xFF222222),
                          border: Border.all(color: Colors.white54),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        practice.turn == Side.white
                            ? 'Ход белых'
                            : 'Ход чёрных',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.white54,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (!practice.annotations.isEmpty) ...[
                        const SizedBox(width: 10),
                        const Icon(
                          Icons.north_east_rounded,
                          size: 13,
                          color: Colors.white54,
                        ),
                        const SizedBox(width: 2),
                        const Text(
                          'с пометками',
                          style: TextStyle(fontSize: 11, color: Colors.white54),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            if (onDelete != null)
              IconButton(
                tooltip: 'Удалить',
                icon: const Icon(Icons.delete_outline_rounded, size: 20),
                color: Colors.redAccent,
                onPressed: onDelete,
              )
            else
              const Icon(Icons.chevron_right_rounded, color: Colors.white38),
          ],
        ),
      ),
    );
  }
}

/// Crisp miniature 8x8 board thumbnail for practice cards.
class _MiniBoardPreview extends StatelessWidget {
  const _MiniBoardPreview({
    required this.board,
    required this.piecePack,
  });

  final Board board;
  final PiecePack piecePack;

  @override
  Widget build(BuildContext context) {
    const size = 76.0;
    const sqSize = size / 8;

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          children: [
            Column(
              children: List.generate(8, (row) {
                return Row(
                  children: List.generate(8, (col) {
                    final rank = 7 - row;
                    final isLight = (col + rank).isOdd;
                    return Container(
                      width: sqSize,
                      height: sqSize,
                      color: isLight ? AppTheme.lightSquare : AppTheme.darkSquare,
                    );
                  }),
                );
              }),
            ),
            for (final (sq, piece) in board.pieces)
              Positioned(
                left: sq.file.value * sqSize,
                top: (7 - sq.rank.value) * sqSize,
                width: sqSize,
                height: sqSize,
                child: ChessPieceWidget(
                  piece: piece,
                  pack: piecePack,
                  size: sqSize,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
