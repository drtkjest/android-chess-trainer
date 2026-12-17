import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/session_snapshot.dart';
import '../../../../core/theme/app_theme.dart';

/// Displays the move strip, non-destructive replay navigation (◀ ▶),
/// and real undo / "continue from here" controls.
class HistoryBar extends StatelessWidget {
  const HistoryBar({
    super.key,
    required this.history,
    required this.viewIndex,
    required this.isViewingHistory,
    required this.canStepBack,
    required this.canStepForward,
    required this.canUndo,
    required this.onGoToFirst,
    required this.onStepBack,
    required this.onStepForward,
    required this.onGoToLatest,
    required this.onJumpToIndex,
    required this.onUndoLastMove,
    required this.onContinueFromViewed,
  });

  final List<SessionSnapshot> history;
  final int viewIndex;
  final bool isViewingHistory;
  final bool canStepBack;
  final bool canStepForward;
  final bool canUndo;

  final VoidCallback onGoToFirst;
  final VoidCallback onStepBack;
  final VoidCallback onStepForward;
  final VoidCallback onGoToLatest;
  final void Function(int index) onJumpToIndex;
  final VoidCallback onUndoLastMove;
  final VoidCallback onContinueFromViewed;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.surfaceBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isViewingHistory) ...[
            _buildHistoryBanner(),
            const SizedBox(height: 6),
          ],
          if (history.length > 1) ...[
            SizedBox(
              height: 30,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: history.length - 1,
                separatorBuilder: (_, _) => const SizedBox(width: 4),
                itemBuilder: (context, idx) {
                  final stepIndex = idx + 1;
                  final snap = history[stepIndex];
                  final isSelected = stepIndex == viewIndex;
                  final moveNum = (idx ~/ 2) + 1;
                  final prefix = idx.isEven ? '$moveNum. ' : '';
                  final label = '$prefix${snap.moveLabel ?? '...'}';

                  return InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => onJumpToIndex(stepIndex),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppTheme.accent.withValues(alpha: 0.28)
                            : AppTheme.surfaceElevated,
                        borderRadius: BorderRadius.circular(8),
                        border: isSelected
                            ? Border.all(color: AppTheme.accent, width: 1.2)
                            : null,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w500,
                          color: isSelected ? Colors.white : Colors.white70,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 6),
          ],
          Row(
            children: [
              _NavIconButton(
                icon: Icons.first_page_rounded,
                tooltip: 'В начало',
                enabled: canStepBack,
                onTap: onGoToFirst,
              ),
              _NavIconButton(
                icon: Icons.chevron_left_rounded,
                tooltip: 'Показать предыдущий ход',
                enabled: canStepBack,
                onTap: onStepBack,
              ),
              _NavIconButton(
                icon: Icons.chevron_right_rounded,
                tooltip: 'Показать следующий ход',
                enabled: canStepForward,
                onTap: onStepForward,
              ),
              _NavIconButton(
                icon: Icons.last_page_rounded,
                tooltip: 'К текущему ходу',
                enabled: canStepForward,
                onTap: onGoToLatest,
              ),
              const Spacer(),
              FilledButton.tonalIcon(
                onPressed: canUndo
                    ? (isViewingHistory ? onContinueFromViewed : onUndoLastMove)
                    : null,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  minimumSize: const Size(0, 34),
                  backgroundColor: isViewingHistory
                      ? Colors.orange.withValues(alpha: 0.25)
                      : AppTheme.surfaceElevated,
                  foregroundColor:
                      isViewingHistory ? Colors.orangeAccent : Colors.white,
                ),
                icon: Icon(
                  isViewingHistory ? Icons.content_cut_rounded : Icons.undo_rounded,
                  size: 16,
                ),
                label: Text(
                  isViewingHistory ? 'Продолжить отсюда' : 'Отменить ход',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.amber.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          const Icon(Icons.history_rounded, size: 16, color: Colors.amber),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Просмотр хода $viewIndex из ${history.length - 1}',
              style: const TextStyle(
                fontSize: 12,
                color: Colors.amber,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: onGoToLatest,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              minimumSize: const Size(0, 26),
              foregroundColor: Colors.amber,
            ),
            child: const Text('Вернуться', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }
}

class _NavIconButton extends StatelessWidget {
  const _NavIconButton({
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: enabled ? onTap : null,
      icon: Icon(icon),
      iconSize: 22,
      visualDensity: VisualDensity.compact,
      color: enabled ? Colors.white : Colors.white24,
    );
  }
}
