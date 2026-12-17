import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';

/// Describes how chess pieces are loaded and rendered.
///
/// Follows the universal 12-file convention used across Lichess, Chess.com,
/// and community piece packs: `wK`, `wQ`, `wR`, `wB`, `wN`, `wP`,
/// `bK`, `bQ`, `bR`, `bB`, `bN`, `bP` (as `.svg` or `.png`).
enum PiecePackSource {
  /// Built-in crisp vector Staunton SVG pieces.
  builtInClassic,

  /// Built-in high-contrast minimalist vector pieces.
  builtInContrast,

  /// Custom `.svg` or `.png` pieces stored in a local folder on the device.
  localDirectory,
}

@immutable
class PiecePack {
  const PiecePack({
    required this.id,
    required this.name,
    required this.source,
    this.directoryPath,
    this.fileExtension = 'svg',
  });

  final String id;
  final String name;
  final PiecePackSource source;

  /// Directory containing `wK.svg`..`bP.svg` (or `.png`) when [source] is [PiecePackSource.localDirectory].
  final String? directoryPath;
  final String fileExtension;

  /// Standard piece code (`wK`, `bN`, `wP`, etc.).
  static String pieceCode(Piece piece) {
    final sidePrefix = piece.color == Side.white ? 'w' : 'b';
    final roleCode = switch (piece.role) {
      Role.king => 'K',
      Role.queen => 'Q',
      Role.rook => 'R',
      Role.bishop => 'B',
      Role.knight => 'N',
      Role.pawn => 'P',
    };
    return '$sidePrefix$roleCode';
  }

  static const classic = PiecePack(
    id: 'classic',
    name: 'Классика (Staunton)',
    source: PiecePackSource.builtInClassic,
  );

  static const contrast = PiecePack(
    id: 'contrast',
    name: 'Контрастные',
    source: PiecePackSource.builtInContrast,
  );

  static const List<PiecePack> builtInPacks = [classic, contrast];
}
