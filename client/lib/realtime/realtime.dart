import 'dart:async';
import 'dart:convert';

import 'package:stomp_dart_client/stomp_dart_client.dart';


/// Where live events arrive. Mirrors the backend's `Topics`.
abstract final class Topics {
  /// message.created, message.updated, message.deleted, typing
  static String channel(String channelId) => '/topic/channels/$channelId';

  /// presence, channels.changed, members.changed, server.updated, server.deleted
  static String server(String serverId) => '/topic/servers/$serverId';

  /// server.removed: only this user hears it
  static String user(String userId) => '/topic/users/$userId';

  static String typing(String channelId) => '/app/channels/$channelId/typing';
}

enum RealtimeStatus {
  /// First connection attempt in progress.
  connecting,
  connected,

  /// Was connected and lost it; retrying. Events may have been missed meanwhile.
  reconnecting,
}

/// One event from a topic: `{"type": ..., "data": {...}}`.
class RealtimeEvent {
  const RealtimeEvent(this.type, this.data);

  final String type;
  final Map<String, Object?> data;

  static RealtimeEvent? tryParse(String? body) {
    if (body == null || body.isEmpty) return null;
    try {
      final json = jsonDecode(body);
      if (json is! Map<String, dynamic> || json['type'] is! String) return null;
      final data = json['data'];
      return RealtimeEvent(json['type'] as String, data is Map<String, dynamic> ? data : const {});
    } on FormatException {
      return null;
    }
  }

  @override
  String toString() => 'RealtimeEvent($type, $data)';
}

/// The live connection to the backend. Widgets never use this directly; notifiers do.
abstract class Realtime {
  RealtimeStatus get status;

  Stream<RealtimeStatus> get statusChanges;

  /// Events published on [destination]. The subscription is made while the stream has
  /// listeners (shared between them) and is made again after every reconnect.
  Stream<RealtimeEvent> events(String destination);

  /// Sends an empty frame to an `/app/...` destination. Dropped while disconnected.
  void send(String destination);

  void dispose();
}

/// Used while signed out: never connects, never emits.
class OfflineRealtime implements Realtime {
  @override
  RealtimeStatus get status => RealtimeStatus.connecting;

  @override
  Stream<RealtimeStatus> get statusChanges => const Stream.empty();

  @override
  Stream<RealtimeEvent> events(String destination) => const Stream.empty();

  @override
  void send(String destination) {}

  @override
  void dispose() {}
}

/// `http://host:8000` -> `ws://host:8000/ws`; `https` -> `wss`.
String websocketUrl(String apiBaseUrl) {
  final base = Uri.parse(apiBaseUrl);
  return base.replace(scheme: base.scheme == 'https' ? 'wss' : 'ws', path: '/ws').toString();
}

/// Gives the access token for a (re)connect; [force] renews it first. Null when signed out.
typedef AccessTokenSource = Future<String?> Function({bool force});

/// STOMP over a WebSocket, authenticated with an access token in the CONNECT frame.
///
/// Access tokens are short-lived, so each (re)connect asks [accessToken] for a current one. If the
/// server refuses the CONNECT (an ERROR frame), the next attempt forces a renewal: a revoked session
/// then fails to renew, which signs the app out.
class StompRealtime implements Realtime {
  // ignore: prefer_initializing_formals
  StompRealtime({required this.url, required AccessTokenSource accessToken}) : _accessToken = accessToken;

  final String url;
  final AccessTokenSource _accessToken;
  final _connectHeaders = <String, String>{};
  var _renewToken = false;

  final _topics = <String, _Topic>{};
  final _statusController = StreamController<RealtimeStatus>.broadcast();
  StompClient? _client;
  var _status = RealtimeStatus.connecting;
  var _disposed = false;

  @override
  RealtimeStatus get status => _status;

  @override
  Stream<RealtimeStatus> get statusChanges => _statusController.stream;

  /// Starts connecting; reconnects on its own after that.
  Future<void> start() async {
    if (_disposed || !await _setToken()) return;
    final client = StompClient(
      config: StompConfig(
        url: url,
        // The same map each time: beforeConnect puts a current token in it before every attempt.
        stompConnectHeaders: _connectHeaders,
        beforeConnect: () async {
          await _setToken();
        },
        // Match the server's 10s heartbeats, so a dead connection is noticed on both ends.
        heartbeatIncoming: const Duration(seconds: 10),
        heartbeatOutgoing: const Duration(seconds: 10),
        reconnectDelay: const Duration(seconds: 3),
        connectionTimeout: const Duration(seconds: 10),
        onConnect: (_) {
          for (final topic in _topics.values) {
            topic.attach(_client!);
          }
          _setStatus(RealtimeStatus.connected);
        },
        onWebSocketDone: _lost,
        onWebSocketError: (_) => _lost(),
        onStompError: (_) {
          _renewToken = true; // most likely the token was refused
          _lost();
        },
      ),
    );
    _client = client;
    client.activate();
  }

  /// Puts a current token into the CONNECT headers. False when signed out.
  Future<bool> _setToken() async {
    try {
      final token = await _accessToken(force: _renewToken);
      _renewToken = false;
      if (token == null) return false;
      _connectHeaders['Authorization'] = 'Bearer $token';
      return true;
    } on Object {
      return _connectHeaders.isNotEmpty; // offline: try with what we have, and renew next time
    }
  }

  void _lost() {
    for (final topic in _topics.values) {
      topic.detach();
    }
    if (_status == RealtimeStatus.connected) _setStatus(RealtimeStatus.reconnecting);
  }

  void _setStatus(RealtimeStatus status) {
    if (_disposed || status == _status) return;
    _status = status;
    _statusController.add(status);
  }

  @override
  Stream<RealtimeEvent> events(String destination) {
    final topic = _topics.putIfAbsent(destination, () {
      late final _Topic created;
      created = _Topic(
        destination,
        onListen: () {
          final client = _client;
          if (client != null && client.connected) created.attach(client);
        },
        // Kept in the map: a later listener on the same stream re-subscribes through onListen.
        onCancel: () => created.detach(unsubscribe: true),
      );
      return created;
    });
    return topic.stream;
  }

  @override
  void send(String destination) {
    final client = _client;
    if (client != null && client.connected) client.send(destination: destination, body: '');
  }

  @override
  void dispose() {
    _disposed = true;
    for (final topic in _topics.values.toList()) {
      topic.close();
    }
    _topics.clear();
    _client?.deactivate();
    _statusController.close();
  }
}

/// One destination: a broadcast stream that holds a STOMP subscription while anyone listens.
class _Topic {
  _Topic(this.destination, {required void Function() onListen, required void Function() onCancel}) {
    _controller = StreamController<RealtimeEvent>.broadcast(onListen: onListen, onCancel: onCancel);
  }

  final String destination;
  late final StreamController<RealtimeEvent> _controller;
  StompUnsubscribe? _unsubscribe;

  Stream<RealtimeEvent> get stream => _controller.stream;

  void attach(StompClient client) {
    if (_unsubscribe != null || !_controller.hasListener) return;
    _unsubscribe = client.subscribe(
      destination: destination,
      callback: (frame) {
        final event = RealtimeEvent.tryParse(frame.body);
        if (event != null && !_controller.isClosed) _controller.add(event);
      },
    );
  }

  /// After a lost connection the old subscription is gone server-side; just forget it.
  void detach({bool unsubscribe = false}) {
    if (unsubscribe) _unsubscribe?.call();
    _unsubscribe = null;
  }

  void close() {
    detach(unsubscribe: true);
    _controller.close();
  }
}
