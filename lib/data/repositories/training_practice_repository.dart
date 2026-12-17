import 'dart:convert';
import 'dart:io' as io;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../domain/models/training_practice.dart';

/// Persists user-created checkmates and puzzles as JSON in app storage.
class TrainingPracticeRepository {
  TrainingPracticeRepository({Future<io.Directory> Function()? directoryProvider})
      : _directoryProvider = directoryProvider ?? getApplicationDocumentsDirectory;

  final Future<io.Directory> Function() _directoryProvider;

  static const _fileName = 'saved_practices.json';

  Future<io.File?> _storageFile() async {
    if (kIsWeb) return null;
    try {
      final dir = await _directoryProvider();
      return io.File('${dir.path}${io.Platform.pathSeparator}$_fileName');
    } catch (_) {
      return null;
    }
  }

  Future<List<TrainingPractice>> loadSaved() async {
    final file = await _storageFile();
    if (file == null || !await file.exists()) return const [];
    try {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final items = <TrainingPractice>[];
      for (final entry in decoded) {
        if (entry is Map<String, dynamic>) {
          final parsed = TrainingPractice.fromJson(entry);
          if (parsed != null) items.add(parsed);
        }
      }
      return items;
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveAll(List<TrainingPractice> practices) async {
    final file = await _storageFile();
    if (file == null) return;
    final encoded = jsonEncode(practices.map((p) => p.toJson()).toList());
    await file.writeAsString(encoded);
  }
}
