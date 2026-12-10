import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_notifier.dart';
import '../channels/channel_models.dart';
import '../core/api_exceptions.dart';
import '../realtime/realtime.dart';
import '../realtime/realtime_providers.dart';
import '../servers/servers_notifier.dart';
import 'voice_engine.dart';
import 'voice_repository.dart';

/// Makes the media engine for each call. Tests swap in a fake.
final voiceEngineFactoryProvider = Provider<VoiceEngine Function()>((ref) => LiveKitVoiceEngine.new);

/// The call the user is in, if any. There is at most one, across all servers.
class VoiceSession {
  const VoiceSession({
    required this.channel,
    required this.status,
    this.participants = const [],
    this.muted = false,
    this.volumes = const {},
  });

  final Channel channel;
  final VoiceStatus status;
  final List<VoiceParticipant> participants;
  final bool muted;

  /// Participant id → the volume the user chose for them. Missing means 1.
  final Map<String, double> volumes;

  VoiceSession copyWith({
    VoiceStatus? status,
    List<VoiceParticipant>? participants,
    bool? muted,
    Map<String, double>? volumes,
  }) => VoiceSession(
    channel: channel,
    status: status ?? this.status,
    participants: participants ?? this.participants,
    muted: muted ?? this.muted,
    volumes: volumes ?? this.volumes,
  );
}

final voiceSessionProvider = NotifierProvider<VoiceSessionNotifier, VoiceSession?>(VoiceSessionNotifier.new);

/// Why the last call ended without the user leaving, for the shell to show once.
final voiceEndedProvider = NotifierProvider<VoiceEndedNotifier, String?>(VoiceEndedNotifier.new);

class VoiceEndedNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? reason) => state = reason;
}

class VoiceSessionNotifier extends Notifier<VoiceSession?> {
  VoiceEngine? _engine;
  StreamSubscription<VoiceRoomState>? _states;

  /// Bumped on every join and leave, so a slow join that lost the race tears itself down.
  var _attempt = 0;

  @override
  VoiceSession? build() {
    // A new user (or logging out) ends the call.
    ref.watch(currentUserProvider.select((u) => u?.id));
    // Leaving or losing the server ends its call too.
    ref.listen(serversProvider, (_, servers) {
      final current = state;
      final list = servers.value;
      if (current != null && list != null && !list.any((s) => s.id == current.channel.serverId)) {
        unawaited(leave());
      }
    });
    ref.onDispose(() => unawaited(_teardown()));
    return null;
  }

  /// Joins [channel]'s call, leaving any other first. Throws [AppException] if the server refuses,
  /// or whatever the engine throws if the media server can't be reached.
  Future<void> join(Channel channel) async {
    if (state?.channel.id == channel.id) return;
    await _teardown();
    final attempt = ++_attempt;
    state = VoiceSession(channel: channel, status: VoiceStatus.connecting);
    ref.read(voiceEndedProvider.notifier).set(null);

    final engine = ref.read(voiceEngineFactoryProvider)();
    _engine = engine;
    _states = engine.states.listen((s) => _apply(attempt, s));
    try {
      final ticket = await ref.read(voiceRepositoryProvider).join(channel.id);
      if (attempt != _attempt) return;
      await engine.connect(ticket.url, ticket.token);
    } catch (_) {
      if (attempt == _attempt) {
        await _teardown();
        state = null;
      }
      rethrow;
    }
  }

  Future<void> leave() async {
    _attempt++;
    final done = _teardown();
    state = null;
    await done;
  }

  Future<void> toggleMute() async {
    final current = state;
    final engine = _engine;
    if (current == null || engine == null) return;
    final muted = !current.muted;
    state = current.copyWith(muted: muted);
    await engine.setMicrophoneEnabled(!muted);
  }

  Future<void> setVolume(String participantId, double volume) async {
    final current = state;
    final engine = _engine;
    if (current == null || engine == null) return;
    state = current.copyWith(volumes: {...current.volumes, participantId: volume});
    await engine.setVolume(participantId, volume);
  }

  void _apply(int attempt, VoiceRoomState room) {
    final current = state;
    if (attempt != _attempt || current == null) return;
    if (room.status == VoiceStatus.disconnected) {
      ref.read(voiceEndedProvider.notifier).set(room.endedBecause);
      unawaited(leave());
      return;
    }
    state = current.copyWith(status: room.status, participants: room.participants);
  }

  Future<void> _teardown() async {
    final engine = _engine;
    final states = _states;
    _engine = null;
    _states = null;
    // Not awaited: nothing depends on it, and the engine's stream may already be closing.
    unawaited(states?.cancel());
    try {
      await engine?.disconnect();
    } catch (_) {
      // Already gone; nothing to clean up.
    }
  }
}

/// Who is in each of a server's voice channels: channel id → user ids. Fetched once, then kept
/// current by voice.changed events; refetched after a reconnect, since events may have been missed.
final voiceRosterProvider = AsyncNotifierProvider.autoDispose
    .family<VoiceRosterNotifier, Map<String, List<String>>, String>(VoiceRosterNotifier.new);

class VoiceRosterNotifier extends AsyncNotifier<Map<String, List<String>>> {
  VoiceRosterNotifier(this.serverId);

  final String serverId;

  @override
  Future<Map<String, List<String>>> build() async {
    final realtime = ref.watch(realtimeProvider);
    final events = realtime.events(Topics.server(serverId)).listen(_onEvent);
    final reconnects = realtime.statusChanges.where((s) => s == RealtimeStatus.connected).listen((_) => refresh());
    ref.onDispose(() {
      events.cancel();
      reconnects.cancel();
    });
    return ref.watch(voiceRepositoryProvider).roster(serverId);
  }

  Future<void> refresh() async {
    try {
      state = AsyncData(await ref.read(voiceRepositoryProvider).roster(serverId));
    } on AppException {
      // keep what we have
    }
  }

  void _onEvent(RealtimeEvent event) {
    final current = state.value;
    if (event.type != 'voice.changed' || current == null) return;
    final channelId = event.data['channelId'];
    final participants = event.data['participants'];
    if (channelId is! String || participants is! List) return;
    final next = {...current};
    if (participants.isEmpty) {
      next.remove(channelId);
    } else {
      next[channelId] = [for (final id in participants) id as String];
    }
    state = AsyncData(next);
  }
}
