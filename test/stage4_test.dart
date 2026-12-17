import 'dart:convert';
import 'dart:io' as io;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:chess_trainer/data/repositories/piece_pack_repository.dart';
import 'package:chess_trainer/data/repositories/training_practice_repository.dart';
import 'package:chess_trainer/domain/models/piece_pack.dart';
import 'package:chess_trainer/domain/models/training_practice.dart';
import 'package:chess_trainer/ui/features/student/view_models/student_view_model.dart';
import 'package:chess_trainer/ui/features/trainer/view_models/trainer_view_model.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Training Practices (Маты и Задачи)', () {
    test('built-in checkmates are valid and deliver checkmate in 1 where expected', () {
      final vm = TrainerViewModel(autoLoadStorage: false);
      final mates = vm.practicesByCategory(TrainingCategory.checkmates);
      expect(mates.length, greaterThanOrEqualTo(6));

      // Scholar's mate: Qxf7#
      final scholar = mates.firstWhere((p) => p.id == 'builtin_mate_scholar');
      vm.loadTrainingPractice(scholar);
      expect(vm.tryMove(Square.h5, Square.f7), MoveAttemptOutcome.moved);
      expect(vm.currentSnapshot.isCheckmate, isTrue);

      // Back-rank mate: Rd8#
      final backrank = mates.firstWhere((p) => p.id == 'builtin_mate_backrank');
      vm.loadTrainingPractice(backrank);
      expect(vm.tryMove(Square.d1, Square.d8), MoveAttemptOutcome.moved);
      expect(vm.currentSnapshot.isCheckmate, isTrue);

      // Smothered mate: Nf7#
      final smothered = mates.firstWhere((p) => p.id == 'builtin_mate_smothered');
      vm.loadTrainingPractice(smothered);
      expect(vm.tryMove(Square.h6, Square.f7), MoveAttemptOutcome.moved);
      expect(vm.currentSnapshot.isCheckmate, isTrue);
    });

    test('saves and reloads user-created practice positions to disk', () async {
      final tempDir = await io.Directory.systemTemp.createTemp('ct_practices_');
      addTearDown(() => tempDir.delete(recursive: true));

      final repo = TrainingPracticeRepository(
        directoryProvider: () async => tempDir,
      );
      final vm = TrainerViewModel(
        practiceRepository: repo,
        autoLoadStorage: false,
      );

      vm.loadTrainingPractice(
        TrainingPractice.builtInPractices.firstWhere(
          (p) => p.id == 'builtin_puzzle_knight_drill',
        ),
      );
      vm.toggleArrow(Square.d5, Square.f6);

      await vm.saveCurrentAsPractice(
        title: 'Моя вилка',
        description: 'Показать другу',
        category: TrainingCategory.puzzles,
        includeAnnotations: true,
      );

      final vmReloaded = TrainerViewModel(
        practiceRepository: repo,
        autoLoadStorage: false,
      );
      await vmReloaded.loadPersistedData();

      final puzzles = vmReloaded.practicesByCategory(TrainingCategory.puzzles);
      final custom = puzzles.firstWhere((p) => p.title == 'Моя вилка');
      expect(custom.isBuiltIn, isFalse);
      expect(custom.annotations.arrows.length, 1);
    });
  });

  group('Custom Piece Pack ZIP import', () {
    test('imports a 12-file SVG ZIP archive inside a nested folder', () async {
      final tempDir = await io.Directory.systemTemp.createTemp('ct_packs_');
      addTearDown(() => tempDir.delete(recursive: true));

      final archive = Archive();
      const dummySvg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10"></svg>';
      final svgBytes = utf8.encode(dummySvg);
      for (final code in PiecePack.allPieceCodes) {
        archive.addFile(ArchiveFile('merida/$code.svg', svgBytes.length, svgBytes));
      }
      final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));

      final repo = PiecePackRepository(directoryProvider: () async => tempDir);
      final result = await repo.importFromZipBytes(
        zipBytes: zipBytes,
        packName: 'Merida Custom',
      );

      expect(result.error, isNull);
      expect(result.pack, isNotNull);
      expect(result.pack!.name, 'Merida Custom');
      expect(result.pack!.fileExtension, 'svg');

      final loaded = await repo.loadCustomPacks();
      expect(loaded.length, 1);
      expect(loaded.first.name, 'Merida Custom');
    });

    test('matches alternative piece file naming conventions', () {
      expect(PiecePackRepository.matchPieceCode('wK'.toLowerCase()), 'wK');
      expect(PiecePackRepository.matchPieceCode('white_knight'), 'wN');
      expect(PiecePackRepository.matchPieceCode('black-queen'), 'bQ');
      expect(PiecePackRepository.matchPieceCode('b_p'), 'bP');
    });
  });

  group('Native Android StudentViewModel <-> TrainerViewModel LAN sync', () {
    test('student connects, receives state, plays black move and sends arrow', () async {
      final trainer = TrainerViewModel(autoLoadStorage: false);
      await trainer.startLanServer(preferredPort: 0);
      addTearDown(trainer.dispose);

      final port = trainer.serverEndpoints.first.port;
      final student = StudentViewModel(hostAddress: '127.0.0.1:$port');
      addTearDown(student.dispose);

      await student.connect();
      // Wait briefly for initial state delivery.
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(student.connectionState, StudentConnectionState.connected);
      expect(trainer.connectedStudentsCount, 1);

      // Trainer plays e2->e4.
      expect(trainer.tryMove(Square.e2, Square.e4), MoveAttemptOutcome.moved);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(student.snapshot.turn, Side.black);

      // Student replies e7->e5 and draws an L-shaped knight arrow.
      student.sendMove(Square.e7, Square.e5);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(trainer.currentSnapshot.moveLabel, 'e5');

      student.sendArrow(Square.g8, Square.f6, via: Square.g6);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(trainer.annotations.arrows.length, 1);
      expect(trainer.annotations.arrows.first.resolvedElbow, Square.g6);
    });
  });
}
