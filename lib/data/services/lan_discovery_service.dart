import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// A trainer session discovered automatically on the local Wi-Fi / Hotspot network.
@immutable
class DiscoveredTrainerRoom {
  const DiscoveredTrainerRoom({
    required this.ip,
    required this.port,
    required this.mode,
    required this.lastSeen,
  });

  final String ip;
  final int port;
  final String mode;
  final DateTime lastSeen;

  String get url => 'http://$ip:$port';
  String get key => '$ip:$port';
}

/// Lightweight UDP broadcast beacon + listener on port 45454 so Android student
/// apps discover the trainer's room automatically in 1 tap (zero extra plugins).
class LanDiscoveryService {
  static const int discoveryPort = 45454;

  RawDatagramSocket? _beaconSocket;
  Timer? _beaconTimer;

  RawDatagramSocket? _listenerSocket;
  Timer? _cleanupTimer;
  final Map<String, DiscoveredTrainerRoom> _rooms = {};

  /// Starts periodic UDP broadcasts announcing the trainer's HTTP/WS port.
  Future<void> startBeacon({
    required int serverPort,
    required String Function() modeProvider,
  }) async {
    await stopBeacon();
    if (kIsWeb) return;

    try {
      final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = true;
      _beaconSocket = socket;

      void sendPulse() {
        final payload = utf8.encode(
          jsonEncode({
            'app': 'chess_trainer',
            'port': serverPort,
            'mode': modeProvider(),
          }),
        );
        try {
          socket.send(
            payload,
            InternetAddress('255.255.255.255'),
            discoveryPort,
          );
        } catch (_) {}
      }

      sendPulse();
      _beaconTimer = Timer.periodic(
        const Duration(milliseconds: 1500),
        (_) => sendPulse(),
      );
    } catch (e) {
      debugPrint('UDP beacon could not start: $e');
    }
  }

  Future<void> stopBeacon() async {
    _beaconTimer?.cancel();
    _beaconTimer = null;
    _beaconSocket?.close();
    _beaconSocket = null;
  }

  /// Listens for trainer UDP beacons on the local network and invokes [onChanged].
  Future<void> startListening(
    void Function(List<DiscoveredTrainerRoom> rooms) onChanged,
  ) async {
    await stopListening();
    if (kIsWeb) return;

    try {
      final socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        discoveryPort,
        reuseAddress: true,
      );
      socket.broadcastEnabled = true;
      _listenerSocket = socket;

      socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        final datagram = socket.receive();
        if (datagram == null) return;
        try {
          final decoded = jsonDecode(utf8.decode(datagram.data));
          if (decoded is Map<String, dynamic> &&
              decoded['app'] == 'chess_trainer') {
            final port = decoded['port'] as int?;
            if (port == null || port <= 0) return;
            final room = DiscoveredTrainerRoom(
              ip: datagram.address.address,
              port: port,
              mode: decoded['mode'] as String? ?? 'match',
              lastSeen: DateTime.now(),
            );
            _rooms[room.key] = room;
            onChanged(_sortedRooms());
          }
        } catch (_) {}
      });

      _cleanupTimer = Timer.periodic(const Duration(seconds: 2), (_) {
        final cutoff = DateTime.now().subtract(const Duration(seconds: 6));
        final before = _rooms.length;
        _rooms.removeWhere((_, r) => r.lastSeen.isBefore(cutoff));
        if (_rooms.length != before) {
          onChanged(_sortedRooms());
        }
      });
    } catch (e) {
      debugPrint('UDP discovery listener could not start: $e');
    }
  }

  List<DiscoveredTrainerRoom> _sortedRooms() {
    final list = _rooms.values.toList()
      ..sort((a, b) => b.lastSeen.compareTo(a.lastSeen));
    return list;
  }

  Future<void> stopListening() async {
    _cleanupTimer?.cancel();
    _cleanupTimer = null;
    _listenerSocket?.close();
    _listenerSocket = null;
    _rooms.clear();
  }
}
