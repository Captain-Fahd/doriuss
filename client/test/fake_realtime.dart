import 'dart:async';

import 'package:client/realtime/realtime.dart';

/// An in-memory [Realtime]: tests push events with [emit] and read what the app sent in [sent].
/// Streams are synchronous, so an emitted event is applied before [emit] returns.
class FakeRealtime implements Realtime {
  var _status = RealtimeStatus.connected;
  final _statusChanges = StreamController<RealtimeStatus>.broadcast(sync: true);
  final _topics = <String, StreamController<RealtimeEvent>>{};

  /// Destinations sent to, in order.
  final sent = <String>[];

  @override
  RealtimeStatus get status => _status;

  @override
  Stream<RealtimeStatus> get statusChanges => _statusChanges.stream;

  @override
  Stream<RealtimeEvent> events(String destination) =>
      _topics.putIfAbsent(destination, () => StreamController<RealtimeEvent>.broadcast(sync: true)).stream;

  bool isSubscribed(String destination) => _topics[destination]?.hasListener ?? false;

  void emit(String destination, String type, Map<String, Object?> data) =>
      _topics[destination]?.add(RealtimeEvent(type, data));

  void setStatus(RealtimeStatus status) {
    _status = status;
    _statusChanges.add(status);
  }

  @override
  void send(String destination) => sent.add(destination);

  @override
  void dispose() {
    for (final topic in _topics.values) {
      topic.close();
    }
    _statusChanges.close();
  }
}
