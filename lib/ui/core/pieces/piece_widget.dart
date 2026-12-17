import 'dart:io' as io;

import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../domain/models/piece_pack.dart';
import 'classic_piece_svgs.dart';

/// Renders a single chess piece using the active [PiecePack].
///
/// Supports built-in SVG packs as well as custom local folders containing
/// `wK..bP` `.svg` or `.png` files downloaded by the user.
class ChessPieceWidget extends StatelessWidget {
  const ChessPieceWidget({
    super.key,
    required this.piece,
    required this.pack,
    this.size,
  });

  final Piece piece;
  final PiecePack pack;
  final double? size;

  @override
  Widget build(BuildContext context) {
    final code = PiecePack.pieceCode(piece);

    if (pack.source == PiecePackSource.localDirectory &&
        !kIsWeb &&
        pack.directoryPath != null) {
      final sep = io.Platform.pathSeparator;
      final file = io.File('${pack.directoryPath}$sep$code.${pack.fileExtension}');
      if (file.existsSync()) {
        if (pack.fileExtension.toLowerCase() == 'svg') {
          return SvgPicture.file(
            file,
            width: size,
            height: size,
            fit: BoxFit.contain,
          );
        }
        return Image.file(
          file,
          width: size,
          height: size,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
        );
      }
    }

    final svgData = BuiltInPieceSvgs.svgFor(
      code,
      highContrast: pack.source == PiecePackSource.builtInContrast,
    );

    return SvgPicture.string(
      svgData,
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
  }
}
