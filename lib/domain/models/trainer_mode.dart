/// High-level training session mode.
enum SessionMode {
  /// Standard chess game from the starting position with full rules.
  match,

  /// Free sandbox starting from an empty board where trainer can place any pieces.
  practice,
}

/// Active interaction tool on the board for the trainer.
enum ToolMode {
  /// Move pieces according to chess rules (or piece drill rules if kings are absent).
  move,

  /// Draw colored arrows between squares.
  arrow,

  /// Place marks (cross, circle, translucent green/red square fill).
  mark,

  /// Place or erase pieces freely on the board (Practice mode).
  edit,
}

/// Who owns a drawn annotation (used to sync and control student drawing rights).
enum AnnotationAuthor {
  trainer,
  student,
}

/// Which side the connected student is allowed to move on the board.
enum StudentSide {
  black('Чёрные'),
  white('Белые'),
  both('Любой');

  const StudentSide(this.label);

  final String label;
}
