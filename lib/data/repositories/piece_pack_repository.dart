import 'dart:convert';
import 'dart:io' as io;

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../domain/models/piece_pack.dart';

/// Result of attempting to import a custom piece pack from ZIP or files.
class PiecePackImportResult {
  const PiecePackImportResult({this.pack, this.error});

  final PiecePack? pack;
  final String? error;
}

/// Manages custom imported `.svg` / `.png` chess piece sets on the device.
class PiecePackRepository {
  PiecePackRepository({Future<io.Directory> Function()? directoryProvider})
      : _directoryProvider = directoryProvider ?? getApplicationDocumentsDirectory;

  final Future<io.Directory> Function() _directoryProvider;

  Future<io.Directory?> _packsRoot() async {
    if (kIsWeb) return null;
    try {
      final docs = await _directoryProvider();
      final dir = io.Directory(
        '${docs.path}${io.Platform.pathSeparator}piece_packs',
      );
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    } catch (_) {
      return null;
    }
  }

  Future<io.File?> _indexFile() async {
    final root = await _packsRoot();
    if (root == null) return null;
    return io.File('${root.path}${io.Platform.pathSeparator}packs.json');
  }

  Future<List<PiecePack>> loadCustomPacks() async {
    final index = await _indexFile();
    if (index == null || !await index.exists()) return const [];
    try {
      final raw = await index.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final packs = <PiecePack>[];
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          final parsed = PiecePack.fromJson(item);
          if (parsed != null &&
              parsed.directoryPath != null &&
              io.Directory(parsed.directoryPath!).existsSync()) {
            packs.add(parsed);
          }
        }
      }
      return packs;
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveIndex(List<PiecePack> packs) async {
    final index = await _indexFile();
    if (index == null) return;
    await index.writeAsString(
      jsonEncode(packs.map((p) => p.toJson()).toList()),
    );
  }

  /// Imports a piece pack from raw ZIP bytes (e.g. downloaded from Lichess / GitHub / forums).
  Future<PiecePackImportResult> importFromZipBytes({
    required Uint8List zipBytes,
    required String packName,
  }) async {
    try {
      final archive = ZipDecoder().decodeBytes(zipBytes);
      final filesByName = <String, Uint8List>{};
      for (final entry in archive.files) {
        if (!entry.isFile) continue;
        final baseName = _baseName(entry.name);
        if (baseName.startsWith('.') || entry.name.contains('__MACOSX')) {
          continue;
        }
        final content = entry.content;
        filesByName[baseName] = Uint8List.fromList(content);
      }
      return await _importFromNamedBytes(
        filesByName: filesByName,
        packName: packName,
      );
    } catch (e) {
      return PiecePackImportResult(
        error: 'Не удалось распаковать ZIP-архив: $e',
      );
    }
  }

  /// Imports a piece pack from a list of picked local `.svg` or `.png` files.
  Future<PiecePackImportResult> importFromFiles({
    required List<({String name, Uint8List bytes})> files,
    required String packName,
  }) async {
    final map = <String, Uint8List>{};
    for (final f in files) {
      map[_baseName(f.name)] = f.bytes;
    }
    return _importFromNamedBytes(filesByName: map, packName: packName);
  }

  Future<PiecePackImportResult> _importFromNamedBytes({
    required Map<String, Uint8List> filesByName,
    required String packName,
  }) async {
    final root = await _packsRoot();
    if (root == null) {
      return const PiecePackImportResult(
        error: 'Импорт файлов недоступен на этой платформе.',
      );
    }

    // Match all 12 standard chess piece files (`wK..bP`) in `.svg` or `.png`.
    final matched = <String, ({String ext, Uint8List bytes})>{};
    for (final entry in filesByName.entries) {
      final lower = entry.key.toLowerCase();
      String? ext;
      if (lower.endsWith('.svg')) {
        ext = 'svg';
      } else if (lower.endsWith('.png')) {
        ext = 'png';
      }
      if (ext == null) continue;

      final stem = lower.substring(0, lower.length - 4);
      final code = matchPieceCode(stem);
      if (code != null) {
        // Prefer SVG if both SVG and PNG exist in the same archive.
        if (!matched.containsKey(code) || ext == 'svg') {
          matched[code] = (ext: ext, bytes: entry.value);
        }
      }
    }

    final missing = PiecePack.allPieceCodes
        .where((c) => !matched.containsKey(c))
        .toList();
    if (missing.isNotEmpty) {
      return PiecePackImportResult(
        error:
            'Не найдены все 12 фигур (нужны wK..bP в .svg или .png). Не хватает: ${missing.join(', ')}',
      );
    }

    // Determine dominant extension (all saved uniformly as svg or png).
    final ext = matched['wK']!.ext;
    final hasMixed = matched.values.any((v) => v.ext != ext);
    if (hasMixed) {
      return const PiecePackImportResult(
        error: 'Все 12 фигур в наборе должны быть одного формата (.svg или .png).',
      );
    }

    final id = 'custom_${DateTime.now().millisecondsSinceEpoch}';
    final packDir = io.Directory(
      '${root.path}${io.Platform.pathSeparator}$id',
    );
    await packDir.create(recursive: true);

    for (final entry in matched.entries) {
      final outFile = io.File(
        '${packDir.path}${io.Platform.pathSeparator}${entry.key}.$ext',
      );
      await outFile.writeAsBytes(entry.value.bytes, flush: true);
    }

    final cleanName = packName.trim().isEmpty ? 'Мой набор' : packName.trim();
    final pack = PiecePack(
      id: id,
      name: cleanName,
      source: PiecePackSource.localDirectory,
      directoryPath: packDir.path,
      fileExtension: ext,
    );

    final existing = await loadCustomPacks();
    await _saveIndex([...existing, pack]);
    return PiecePackImportResult(pack: pack);
  }

  Future<void> deleteCustomPack(String packId) async {
    final existing = await loadCustomPacks();
    final target = existing.where((p) => p.id == packId).firstOrNull;
    final remaining = existing.where((p) => p.id != packId).toList();
    await _saveIndex(remaining);

    if (target?.directoryPath != null) {
      final dir = io.Directory(target!.directoryPath!);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    }
  }

  /// Matches common chess piece file names (`wK`, `wk`, `w_k`, `white_king`,
  /// `bN`, `black-knight`, etc.) to standard 2-letter codes (`wK..bP`).
  static String? matchPieceCode(String stemLower) {
    final compact = stemLower.replaceAll(RegExp(r'[\s_\-]+'), '');

    const directMap = {
      'wk': 'wK', 'wq': 'wQ', 'wr': 'wR', 'wb': 'wB', 'wn': 'wN', 'wp': 'wP',
      'bk': 'bK', 'bq': 'bQ', 'br': 'bR', 'bb': 'bB', 'bn': 'bN', 'bp': 'bP',
      'whiteking': 'wK', 'whitequeen': 'wQ', 'whiterook': 'wR',
      'whitebishop': 'wB', 'whiteknight': 'wN', 'whitepawn': 'wP',
      'blackking': 'bK', 'blackqueen': 'bQ', 'blackrook': 'bR',
      'blackbishop': 'bB', 'blackknight': 'bN', 'blackpawn': 'bP',
    };
    return directMap[compact];
  }

  static String _baseName(String path) {
    final normalized = path.replaceAll('\\', '/');
    final idx = normalized.lastIndexOf('/');
    return idx >= 0 ? normalized.substring(idx + 1) : normalized;
  }
}
