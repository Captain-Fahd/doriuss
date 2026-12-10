import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:livekit_client/livekit_client.dart' as lk;

enum VoiceStatus { connecting, connected, reconnecting, disconnected }

/// Someone in a call, as the media server sees them.
class VoiceParticipant {
  const VoiceParticipant({
    required this.id,
    required this.name,
    required this.speaking,
    required this.muted,
    required this.isLocal,
  });

  /// The user id (LiveKit identity).
  final String id;
  final String name;
  final bool speaking;
  final bool muted;
  final bool isLocal;
}

/// A snapshot of the call, emitted whenever anything in it changes.
class VoiceRoomState {
  const VoiceRoomState({required this.status, required this.participants, this.endedBecause});

  final VoiceStatus status;

  /// The local user first, then everyone else in the order they joined.
  final List<VoiceParticipant> participants;

  /// Why the media server ended the call, when it wasn't us leaving.
  final String? endedBecause;
}

/// The media side of a voice channel, kept behind an interface so tests can run without WebRTC.
abstract class VoiceEngine {
  Stream<VoiceRoomState> get states;

  /// Connects and turns the microphone on. Throws if the media server can't be reached.
  Future<void> connect(String url, String token);

  Future<void> setMicrophoneEnabled(bool enabled);

  /// How loud one person is for us only: 0 is silent, 1 as sent, up to 2.
  Future<void> setVolume(String participantId, double volume);

  Future<void> disconnect();
}

/// [VoiceEngine] on LiveKit. One instance per call.
class LiveKitVoiceEngine implements VoiceEngine {
  final _room = lk.Room(
    roomOptions: const lk.RoomOptions(
      defaultAudioCaptureOptions: lk.AudioCaptureOptions(
        echoCancellation: true,
        noiseSuppression: true,
        autoGainControl: true,
      ),
    ),
  );
  late final _listener = _room.createListener();
  final _states = StreamController<VoiceRoomState>.broadcast();
  final _volumes = <String, double>{};
  var _status = VoiceStatus.connecting;
  String? _endedBecause;
  var _leaving = false;

  @override
  Stream<VoiceRoomState> get states => _states.stream;

  @override
  Future<void> connect(String url, String token) async {
    _listener
      ..on<lk.RoomReconnectingEvent>((_) => _set(VoiceStatus.reconnecting))
      ..on<lk.RoomReconnectedEvent>((_) => _set(VoiceStatus.connected))
      ..on<lk.RoomDisconnectedEvent>((event) {
        if (!_leaving) _endedBecause = _describe(event.reason);
        _set(VoiceStatus.disconnected);
      })
      ..on<lk.ParticipantConnectedEvent>((_) => _emit())
      ..on<lk.ParticipantDisconnectedEvent>((_) => _emit())
      ..on<lk.ActiveSpeakersChangedEvent>((_) => _emit())
      ..on<lk.TrackMutedEvent>((_) => _emit())
      ..on<lk.TrackUnmutedEvent>((_) => _emit())
      ..on<lk.LocalTrackPublishedEvent>((_) => _emit())
      ..on<lk.TrackSubscribedEvent>((event) {
        final volume = _volumes[event.participant.identity];
        if (volume != null) unawaited(_applyVolume(event.track, volume));
        _emit();
      });
    _emit();
    await _room.connect(url, token);
    _status = VoiceStatus.connected;
    _emit();
    await _room.localParticipant?.setMicrophoneEnabled(true);
    _emit();
  }

  @override
  Future<void> setMicrophoneEnabled(bool enabled) async {
    await _room.localParticipant?.setMicrophoneEnabled(enabled);
    _emit();
  }

  @override
  Future<void> setVolume(String participantId, double volume) async {
    _volumes[participantId] = volume;
    final participant = _room.remoteParticipants[participantId];
    if (participant == null) return;
    for (final publication in participant.audioTrackPublications) {
      final track = publication.track;
      if (track != null) await _applyVolume(track, volume);
    }
  }

  @override
  Future<void> disconnect() async {
    _leaving = true;
    try {
      await _room.disconnect();
    } finally {
      await _listener.dispose();
      await _room.dispose();
      unawaited(_states.close());
    }
  }

  static Future<void> _applyVolume(lk.Track track, double volume) =>
      rtc.Helper.setVolume(volume, track.mediaStreamTrack);

  void _set(VoiceStatus status) {
    _status = status;
    _emit();
  }

  void _emit() {
    if (_states.isClosed) return;
    final local = _room.localParticipant;
    _states.add(
      VoiceRoomState(
        status: _status,
        endedBecause: _endedBecause,
        participants: [
          if (local != null) _participant(local, isLocal: true),
          for (final p in _room.remoteParticipants.values) _participant(p, isLocal: false),
        ],
      ),
    );
  }

  static VoiceParticipant _participant(lk.Participant p, {required bool isLocal}) => VoiceParticipant(
    id: p.identity,
    name: p.name.isEmpty ? p.identity : p.name,
    speaking: p.isSpeaking,
    muted: p.isMuted,
    isLocal: isLocal,
  );

  static String _describe(lk.DisconnectReason? reason) => switch (reason) {
    lk.DisconnectReason.duplicateIdentity => 'You joined this call from another device',
    lk.DisconnectReason.participantRemoved => 'You were removed from the call',
    lk.DisconnectReason.roomDeleted => 'The call was closed',
    lk.DisconnectReason.serverShutdown => 'The voice server restarted',
    _ => 'Lost the connection to the voice server',
  };
}
