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

  /// Custom pieces served over HTTP by the Trainer's LAN host to a Student app.
  networkHost,
}

@immutable
class PiecePack {
  const PiecePack({
    required this.id,
    required this.name,
    required this.source,
    this.directoryPath,
    this.hostBaseUrl,
    this.fileExtension = 'svg',
  });

  final String id;
  final String name;
  final PiecePackSource source;

  /// Directory containing `wK..bP` when [source] is [PiecePackSource.localDirectory].
  final String? directoryPath;

  /// Base URL like `http://192.168.1.10:8080` when [source] is [PiecePackSource.networkHost].
  final String? hostBaseUrl;

  final String fileExtension;

  bool get isBuiltIn =>
      source == PiecePackSource.builtInClassic ||
      source == PiecePackSource.builtInContrast;

  static const List<String> allPieceCodes = [
    'wK', 'wQ', 'wR', 'wB', 'wN', 'wP',
    'bK', 'bQ', 'bR', 'bB', 'bN', 'bP',
  ];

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

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'source': source.name,
        if (directoryPath != null) 'directoryPath': directoryPath,
        'fileExtension': fileExtension,
      };

  static PiecePack? fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String?;
    final name = json['name'] as String?;
    if (id == null || name == null) return null;
    final source = PiecePackSource.values.firstWhere(
      (s) => s.name == json['source'],
      orElse: () => PiecePackSource.localDirectory,
    );
    return PiecePack(
      id: id,
      name: name,
      source: source,
      directoryPath: json['directoryPath'] as String?,
      fileExtension: json['fileExtension'] as String? ?? 'svg',
    );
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
