import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// Represents an incoming action sent by a connected student browser.
class StudentClientMessage {
  const StudentClientMessage({
    required this.type,
    required this.payload,
  });

  final String type;
  final Map<String, dynamic> payload;
}

/// Describes an active network address where the LAN server is reachable.
class LanEndpoint {
  const LanEndpoint({
    required this.ip,
    required this.port,
    required this.interfaceName,
  });

  final String ip;
  final int port;
  final String interfaceName;

  String get url => 'http://$ip:$port';
}

/// Embedded HTTP + WebSocket server running directly inside the Android host app.
///
/// Serves the self-contained offline Student Web Client on `GET /`,
/// piece SVGs on `GET /pieces/<code>.svg`, and real-time sync over `GET /ws`.
class LanServerService {
  LanServerService({
    required this.htmlBuilder,
    required this.pieceSvgProvider,
    required this.statePayloadProvider,
    required this.onClientMessage,
    required this.onClientCountChanged,
  });

  final String Function() htmlBuilder;
  final String? Function(String pieceCode) pieceSvgProvider;
  final Map<String, dynamic> Function() statePayloadProvider;
  final void Function(StudentClientMessage message) onClientMessage;
  final void Function(int connectedClients) onClientCountChanged;

  HttpServer? _server;
  final Set<WebSocket> _clients = {};
  List<LanEndpoint> _endpoints = const [];

  bool get isRunning => _server != null;
  int get port => _server?.port ?? 0;
  int get clientCount => _clients.length;
  List<LanEndpoint> get endpoints => List.unmodifiable(_endpoints);
  LanEndpoint? get primaryEndpoint =>
      _endpoints.isNotEmpty ? _endpoints.first : null;

  /// Starts the HTTP + WebSocket server on [preferredPort] (falling back to any
  /// free OS port if busy) and discovers local Wi-Fi / Hotspot IPv4 addresses.
  Future<List<LanEndpoint>> start({int preferredPort = 8080}) async {
    if (_server != null) {
      _endpoints = await discoverLanEndpoints(_server!.port);
      return _endpoints;
    }
    if (kIsWeb) {
      throw UnsupportedError('LAN host server is not supported on Web.');
    }

    HttpServer server;
    try {
      server = await HttpServer.bind(
        InternetAddress.anyIPv4,
        preferredPort,
        shared: true,
      );
    } on SocketException {
      server = await HttpServer.bind(
        InternetAddress.anyIPv4,
        0,
        shared: true,
      );
    }

    _server = server;
    _endpoints = await discoverLanEndpoints(server.port);

    server.listen(
      _handleHttpRequest,
      onError: (Object error) {
        debugPrint('LanServerService error: $error');
      },
    );

    return _endpoints;
  }

  /// Refreshes the list of available Wi-Fi / Hotspot IPv4 endpoints (useful if
  /// the trainer toggles Wi-Fi or turns on Mobile Hotspot after starting).
  Future<List<LanEndpoint>> refreshEndpoints() async {
    if (_server == null) return const [];
    _endpoints = await discoverLanEndpoints(_server!.port);
    return _endpoints;
  }

  /// Broadcasts the current trainer state snapshot to all connected students.
  void broadcastState() {
    if (_clients.isEmpty) return;
    final payload = statePayloadProvider();
    final encoded = jsonEncode({'type': 'state', ...payload});

    final dead = <WebSocket>[];
    for (final socket in _clients) {
      if (socket.readyState == WebSocket.open) {
        try {
          socket.add(encoded);
        } catch (_) {
          dead.add(socket);
        }
      } else {
        dead.add(socket);
      }
    }

    if (dead.isNotEmpty) {
      _clients.removeAll(dead);
      onClientCountChanged(_clients.length);
    }
  }

  /// Stops the server and cleanly closes all connected student WebSockets.
  Future<void> stop() async {
    final sockets = List<WebSocket>.from(_clients);
    _clients.clear();
    onClientCountChanged(0);

    for (final ws in sockets) {
      try {
        await ws.close(WebSocketStatus.goingAway, 'Trainer stopped session');
      } catch (_) {}
    }

    final srv = _server;
    _server = null;
    _endpoints = const [];
    if (srv != null) {
      await srv.close(force: true);
    }
  }

  Future<void> _handleHttpRequest(HttpRequest request) async {
    final path = request.uri.path;

    if (path == '/ws' && WebSocketTransformer.isUpgradeRequest(request)) {
      try {
        final socket = await WebSocketTransformer.upgrade(request);
        _registerClient(socket);
      } catch (e) {
        debugPrint('WebSocket upgrade failed: $e');
      }
      return;
    }

    if (path == '/' || path == '/index.html') {
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType('text', 'html', charset: 'utf-8')
        ..headers.set('Cache-Control', 'no-store')
        ..write(htmlBuilder());
      await request.response.close();
      return;
    }

    if (path.startsWith('/pieces/') && path.endsWith('.svg')) {
      final code = path.substring('/pieces/'.length, path.length - 4);
      final svg = pieceSvgProvider(code);
      if (svg != null) {
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType('image', 'svg+xml', charset: 'utf-8')
          ..headers.set('Cache-Control', 'no-cache')
          ..write(svg);
        await request.response.close();
        return;
      }
    }

    if (path == '/health') {
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'ok': true, 'clients': _clients.length}));
      await request.response.close();
      return;
    }

    request.response
      ..statusCode = HttpStatus.notFound
      ..write('Not found');
    await request.response.close();
  }

  void _registerClient(WebSocket socket) {
    _clients.add(socket);
    onClientCountChanged(_clients.length);

    // Send initial full board state right away.
    try {
      final initial = jsonEncode({'type': 'state', ...statePayloadProvider()});
      socket.add(initial);
    } catch (_) {}

    socket.listen(
      (dynamic data) {
        if (data is! String) return;
        try {
          final decoded = jsonDecode(data);
          if (decoded is Map<String, dynamic>) {
            final type = decoded['type'] as String? ?? '';
            if (type == 'ping') {
              socket.add(jsonEncode({'type': 'pong'}));
              return;
            }
            onClientMessage(StudentClientMessage(type: type, payload: decoded));
          }
        } catch (e) {
          debugPrint('Invalid message from student: $e');
        }
      },
      onDone: () {
        if (_clients.remove(socket)) {
          onClientCountChanged(_clients.length);
        }
      },
      onError: (_) {
        if (_clients.remove(socket)) {
          onClientCountChanged(_clients.length);
        }
      },
      cancelOnError: true,
    );
  }

  /// Discovers local IPv4 addresses sorted with Wi-Fi / Hotspot first.
  static Future<List<LanEndpoint>> discoverLanEndpoints(int port) async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLinkLocal: false,
      includeLoopback: false,
    );

    final scored = <(int, LanEndpoint)>[];
    for (final iface in interfaces) {
      final name = iface.name.toLowerCase();
      for (final addr in iface.addresses) {
        final ip = addr.address;
        if (addr.isLoopback || ip.startsWith('169.254.')) continue;

        final score = _interfaceScore(name, ip);
        if (score < 0) continue;

        scored.add((
          score,
          LanEndpoint(ip: ip, port: port, interfaceName: iface.name),
        ));
      }
    }

    scored.sort((a, b) => b.$1.compareTo(a.$1));
    return scored.map((e) => e.$2).toList();
  }

  static int _interfaceScore(String name, String ip) {
    // Exclude cellular data, VPN tunnels, and virtual dummy interfaces.
    const ignoredPrefixes = ['rmnet', 'ccmni', 'tun', 'tap', 'ppp', 'dummy', 'p2p'];
    for (final prefix in ignoredPrefixes) {
      if (name.startsWith(prefix)) return -1;
    }

    int score = 0;
    // Prefer Wi-Fi and Android Mobile Hotspot interfaces.
    if (name.contains('wlan') ||
        name.contains('wi-fi') ||
        name.contains('wifi') ||
        name.startsWith('ap') ||
        name.contains('swlan') ||
        name.contains('softap') ||
        name == 'en0') {
      score += 100;
    }
    if (ip.startsWith('192.168.')) {
      score += 50;
    } else if (ip.startsWith('10.')) {
      score += 30;
    } else if (ip.startsWith('172.')) {
      score += 20;
    }
    return score;
  }
}
