import 'package:chess_trainer/domain/models/board_annotations.dart';
import 'package:chess_trainer/domain/models/trainer_mode.dart';
import 'package:chess_trainer/main.dart';
import 'package:chess_trainer/ui/features/trainer/view_models/trainer_view_model.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TrainerViewModel - Match mode & History', () {
    test('plays legal moves, supports non-destructive replay and real undo', () {
      final vm = TrainerViewModel(initialMode: SessionMode.match);
      expect(vm.currentSnapshot.board, Board.standard);
      expect(vm.history.length, 1);

      expect(vm.tryMove(Square.e2, Square.e4), MoveAttemptOutcome.moved);
      expect(vm.tryMove(Square.e7, Square.e5), MoveAttemptOutcome.moved);
      expect(vm.history.length, 3);
      expect(vm.currentSnapshot.moveLabel, 'e5');

      // Non-destructive replay ("картинка") keeps full history intact.
      vm.stepBack();
      expect(vm.isViewingHistory, isTrue);
      expect(vm.viewIndex, 1);
      expect(vm.history.length, 3);
      expect(vm.currentSnapshot.moveLabel, 'e4');

      // Moving while viewing history is blocked until user returns or branches.
      expect(
        vm.tryMove(Square.d7, Square.d5),
        MoveAttemptOutcome.blockedByHistoryView,
      );

      // Returning to latest restores the full game.
      vm.goToLatest();
      expect(vm.isViewingHistory, isFalse);
      expect(vm.viewIndex, 2);

      // Real undo removes the last move completely.
      vm.undoLastMove();
      expect(vm.history.length, 2);
      expect(vm.currentSnapshot.turn, Side.black);

      // Branching from an earlier viewed move truncates subsequent moves.
      expect(vm.tryMove(Square.c7, Square.c5), MoveAttemptOutcome.moved);
      expect(vm.history.length, 3);
      vm.goToFirst();
      expect(vm.viewIndex, 0);
      vm.continueFromViewedPosition();
      expect(vm.history.length, 1);
      expect(vm.isViewingHistory, isFalse);
    });
  });

  group('TrainerViewModel - Annotations (Arrows & Marks)', () {
    test('arrows avoid stacking on same vector and respect student toggle', () {
      final vm = TrainerViewModel();

      vm.setActiveArrowColor(ArrowColor.green);
      vm.toggleArrow(Square.e2, Square.e4);
      expect(vm.annotations.arrows.length, 1);
      expect(vm.annotations.arrows.first.color, ArrowColor.green);

      // Different color on same vector replaces instead of stacking.
      vm.setActiveArrowColor(ArrowColor.red);
      vm.toggleArrow(Square.e2, Square.e4);
      expect(vm.annotations.arrows.length, 1);
      expect(vm.annotations.arrows.first.color, ArrowColor.red);

      // Opposite arrow (e4->e2) coexists cleanly.
      vm.toggleArrow(Square.e4, Square.e2);
      expect(vm.annotations.arrows.length, 2);

      // Repeating exact same arrow removes it.
      vm.toggleArrow(Square.e2, Square.e4);
      expect(vm.annotations.arrows.length, 1);

      // Student arrow toggle works.
      vm.toggleStudentArrowsEnabled(); // now false
      vm.toggleArrow(
        Square.g1,
        Square.f3,
        author: AnnotationAuthor.student,
        colorOverride: ArrowColor.blue,
      );
      expect(vm.annotations.arrows.length, 1);

      vm.toggleStudentArrowsEnabled(); // now true
      vm.toggleArrow(
        Square.g1,
        Square.f3,
        author: AnnotationAuthor.student,
        colorOverride: ArrowColor.blue,
      );
      expect(vm.annotations.arrows.length, 2);
    });

    test('knight arrows resolve L-shaped elbows and blue/purple fills work', () {
      final vm = TrainerViewModel();

      // Default knight arrow resolves longer leg first (b1 -> b3 -> c3).
      vm.toggleArrow(Square.b1, Square.c3);
      expect(vm.annotations.arrows.single.isKnightJump, isTrue);
      expect(vm.annotations.arrows.single.resolvedElbow, Square.b3);

      // Explicit elbow via c1 replaces the bend without stacking.
      vm.toggleArrow(Square.b1, Square.c3, via: Square.c1);
      expect(vm.annotations.arrows.length, 1);
      expect(vm.annotations.arrows.single.resolvedElbow, Square.c1);

      // New blue and purple fill marks.
      vm.setActiveMarkType(SquareMarkType.blueFill);
      vm.toggleMark(Square.e4);
      expect(vm.annotations.marks[Square.e4]?.fill, SquareMarkType.blueFill);

      vm.setActiveMarkType(SquareMarkType.purpleFill);
      vm.toggleMark(Square.e4);
      expect(vm.annotations.marks[Square.e4]?.fill, SquareMarkType.purpleFill);
    });

    test('square marks allow combining fill and symbol and toggling cleanly', () {
      final vm = TrainerViewModel();

      vm.setActiveMarkType(SquareMarkType.redFill);
      vm.toggleMark(Square.f7);
      vm.setActiveMarkType(SquareMarkType.cross);
      vm.toggleMark(Square.f7);

      final mark = vm.annotations.marks[Square.f7];
      expect(mark?.fill, SquareMarkType.redFill);
      expect(mark?.symbol, SquareMarkType.cross);

      // Toggling cross off keeps red fill.
      vm.toggleMark(Square.f7);
      expect(vm.annotations.marks[Square.f7]?.fill, SquareMarkType.redFill);
      expect(vm.annotations.marks[Square.f7]?.symbol, isNull);
    });
  });

  group('TrainerViewModel - Practice mode (empty board & kingless drills)', () {
    test('starts empty, places pieces, and allows kingless knight drills', () {
      final vm = TrainerViewModel(initialMode: SessionMode.practice);
      expect(vm.currentSnapshot.board.occupied.isEmpty, isTrue);
      expect(vm.toolMode, ToolMode.edit);

      // Place a single white knight on d4 (no kings on board!).
      vm.selectEditorPiece(Piece.whiteKnight);
      vm.applyEditorTap(Square.d4);
      expect(vm.currentSnapshot.board.pieceAt(Square.d4), Piece.whiteKnight);
      expect(vm.currentSnapshot.hasFullRules, isFalse);

      // Switch to move tool and practice moving the knight legally.
      vm.setToolMode(ToolMode.move);
      expect(vm.tryMove(Square.d4, Square.e6), MoveAttemptOutcome.moved);
      expect(vm.currentSnapshot.board.pieceAt(Square.e6), Piece.whiteKnight);

      // Since only white pieces exist, white can keep practicing moves.
      expect(vm.tryMove(Square.e6, Square.f4), MoveAttemptOutcome.moved);
      expect(vm.currentSnapshot.board.pieceAt(Square.f4), Piece.whiteKnight);

      // Illegal knight move is rejected.
      expect(vm.tryMove(Square.f4, Square.f5), MoveAttemptOutcome.illegal);
    });
  });

  testWidgets('ChessTrainerApp renders both Match and Practice modes',
      (WidgetTester tester) async {
    await tester.pumpWidget(const ChessTrainerApp());

    expect(find.text('Партия'), findsOneWidget);
    expect(find.text('Практика'), findsOneWidget);
    expect(find.text('Ход белых'), findsOneWidget);

    await tester.tap(find.text('Практика'));
    await tester.pumpAndSettle();

    expect(find.text('Фигуры'), findsOneWidget);
    expect(find.text('Ластик'), findsOneWidget);
  });
}
