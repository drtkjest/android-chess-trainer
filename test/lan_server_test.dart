import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;

import 'package:chess_trainer/domain/models/trainer_mode.dart';
import 'package:chess_trainer/ui/features/trainer/view_models/trainer_view_model.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('LAN server serves offline client HTML, piece SVGs, and syncs moves & arrows',
      () async {
    final vm = TrainerViewModel(initialMode: SessionMode.match);
    await vm.startLanServer(preferredPort: 0);
    addTearDown(vm.dispose);

    expect(vm.isServerRunning, isTrue);
    final port =
        vm.serverEndpoints.isNotEmpty ? vm.serverEndpoints.first.port : 0;
    expect(port, greaterThan(0));

    // 1. Verify HTTP client page & piece SVG serving.
    final http = io.HttpClient();
    addTearDown(http.close);

    final indexReq = await http.get('127.0.0.1', port, '/');
    final indexResp = await indexReq.close();
    final html = await indexResp.transform(utf8.decoder).join();
    expect(indexResp.statusCode, io.HttpStatus.ok);
    expect(html, contains('Chess Trainer'));

    final svgReq = await http.get('127.0.0.1', port, '/pieces/wN.svg');
    final svgResp = await svgReq.close();
    final svg = await svgResp.transform(utf8.decoder).join();
    expect(svgResp.statusCode, io.HttpStatus.ok);
    expect(svg, contains('<svg'));

    // 2. Verify bidirectional WebSocket sync.
    final ws = await io.WebSocket.connect('ws://127.0.0.1:$port/ws');
    addTearDown(ws.close);

    final messages = StreamController<Map<String, dynamic>>.broadcast();
    addTearDown(messages.close);
    ws.listen((data) {
      if (data is String) {
        messages.add(jsonDecode(data) as Map<String, dynamic>);
      }
    });

    final initial = await messages.stream.first;
    expect(initial['type'], 'state');
    expect(initial['studentSide'], 'black');
    expect((initial['legalMoves'] as Map).containsKey('e2'), isTrue);

    // Trainer plays e2->e4; student receives updated state.
    final afterTrainerMoveFuture = messages.stream.first;
    expect(vm.tryMove(Square.e2, Square.e4), MoveAttemptOutcome.moved);
    final afterTrainerMove = await afterTrainerMoveFuture;
    expect(afterTrainerMove['snapshot']['turn'], 'black');

    // Student sends a black move (e7->e5) and an L-shaped knight arrow.
    final afterStudentMoveFuture = messages.stream.first;
    ws.add(jsonEncode({'type': 'move', 'from': 'e7', 'to': 'e5'}));
    final afterStudentMove = await afterStudentMoveFuture;
    expect(vm.currentSnapshot.moveLabel, 'e5');
    expect(afterStudentMove['snapshot']['turn'], 'white');

    final afterArrowFuture = messages.stream.first;
    ws.add(jsonEncode({
      'type': 'arrow',
      'from': 'g8',
      'to': 'f6',
      'color': 'blue',
      'via': 'g6',
    }));
    await afterArrowFuture;
    expect(vm.annotations.arrows.length, 1);
    expect(vm.annotations.arrows.first.author, AnnotationAuthor.student);
    expect(vm.annotations.arrows.first.resolvedElbow, Square.g6);
  });
}
