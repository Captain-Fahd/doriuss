import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:livekit_client/livekit_client.dart' as lk;

enum VoiceStatus { connecting, connected, reconnecting, disconnected }

/// The call's end-to-end encryption key, from the backend. [index] is its slot in the key ring;
/// it changes each time the key is replaced, so frames say which key they were sealed with.
class CallKey {
  const CallKey({required this.key, required this.index});

  final String key;
  final int index;
}

/// A video stream in the call, opaque outside the engine. Render it with [VoiceEngine.video].
class VoiceVideo {
  const VoiceVideo(this.id, this.handle);

  /// Stable while the stream lasts, for keys and for picking what's in the spotlight.
  final String id;
  final Object handle;
}

/// Someone in a call, as the media server sees them.
class VoiceParticipant {
  const VoiceParticipant({
    required this.id,
    required this.name,
    required this.speaking,
    required this.muted,
    required this.isLocal,
    this.camera,
    this.screen,
    this.undecryptable = false,
  });

  /// The user id (LiveKit identity).
  final String id;
  final String name;
  final bool speaking;
  final bool muted;
  final bool isLocal;
  final VoiceVideo? camera;
  final VoiceVideo? screen;

  /// Their media arrives but can't be decrypted with our key: one of us has an outdated key.
  final bool undecryptable;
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

  /// Connects with every track end-to-end encrypted under [key], and turns the microphone on.
  /// Throws if the media server can't be reached.
  Future<void> connect(String url, String token, CallKey key);

  /// Switches to a replaced key: new frames are sealed with it, and frames under the old one still open.
  Future<void> setKey(CallKey key);

  Future<void> setMicrophoneEnabled(bool enabled);

  Future<void> setCameraEnabled(bool enabled);

  /// Whether sharing computer audio also sends everyone the call itself, as it plays on this
  /// computer. True on Linux, which can only record everything the speakers play; Windows leaves
  /// this app out (or records just the shared window's app).
  bool get shareAudioEchoesCall;

  /// Asks what to share (a window or a screen) and starts sharing it, with the computer's audio if
  /// [withAudio] and the platform can capture it. Returns false if the user cancelled.
  Future<bool> startScreenShare(BuildContext context, {required bool withAudio});

  Future<void> stopScreenShare();

  /// How loud one person is for us only: 0 is silent, 1 as sent, up to 2. Covers their shared audio too.
  Future<void> setVolume(String participantId, double volume);

  /// Draws [video]; [cover] crops to fill (cameras), otherwise it fits whole (screens).
  Widget video(VoiceVideo video, {bool cover = false, bool mirror = false});

  Future<void> disconnect();
}

/// [VoiceEngine] on LiveKit, with shared-key end-to-end encryption. One instance per call.
class LiveKitVoiceEngine implements VoiceEngine {
  lk.Room? _room;
  lk.BaseKeyProvider? _keys;
  lk.EventsListener<lk.RoomEvent>? _listener;
  final _states = StreamController<VoiceRoomState>.broadcast();
  final _volumes = <String, double>{};
  final _undecryptable = <String>{};
  var _status = VoiceStatus.connecting;
  String? _endedBecause;
  var _leaving = false;

  @override
  Stream<VoiceRoomState> get states => _states.stream;

  @override
  Future<void> connect(String url, String token, CallKey key) async {
    final keys = await lk.BaseKeyProvider.create();
    await keys.setSharedKey(key.key, keyIndex: key.index);
    _keys = keys;
    final room = lk.Room(
      roomOptions: lk.RoomOptions(
        encryption: lk.E2EEOptions(keyProvider: keys),
        defaultAudioCaptureOptions: const lk.AudioCaptureOptions(
          echoCancellation: true,
          noiseSuppression: true,
          autoGainControl: true,
        ),
        defaultCameraCaptureOptions: const lk.CameraCaptureOptions(params: lk.VideoParametersPresets.h720_169),
        defaultScreenShareCaptureOptions: const lk.ScreenShareCaptureOptions(
          params: lk.VideoParametersPresets.screenShareH1080FPS30,
          maxFrameRate: 30,
        ),
        defaultVideoPublishOptions: const lk.VideoPublishOptions(
          screenShareEncoding: lk.VideoEncoding(maxBitrate: 4000000, maxFramerate: 30),
        ),
      ),
    );
    _room = room;
    _listener = room.createListener()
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
      ..on<lk.LocalTrackUnpublishedEvent>((_) => _emit())
      ..on<lk.TrackUnsubscribedEvent>((_) => _emit())
      ..on<lk.TrackE2EEStateEvent>((event) {
        final failed = event.state == lk.E2EEState.kDecryptionFailed || event.state == lk.E2EEState.kMissingKey;
        final changed = failed
            ? _undecryptable.add(event.participant.identity)
            : event.state == lk.E2EEState.kOk && _undecryptable.remove(event.participant.identity);
        if (changed) _emit();
      })
      ..on<lk.TrackSubscribedEvent>((event) {
        final volume = _volumes[event.participant.identity];
        if (volume != null && event.track is lk.AudioTrack) unawaited(_applyVolume(event.track, volume));
        _emit();
      });
    _emit();
    await room.connect(url, token);
    _status = VoiceStatus.connected;
    _emit();
    await room.localParticipant?.setMicrophoneEnabled(true);
    _emit();
  }

  @override
  Future<void> setKey(CallKey key) async {
    await _keys?.setSharedKey(key.key, keyIndex: key.index);
    await _room?.e2eeManager?.setKeyIndex(key.index);
  }

  @override
  Future<void> setMicrophoneEnabled(bool enabled) async {
    await _room?.localParticipant?.setMicrophoneEnabled(enabled);
    _emit();
  }

  @override
  Future<void> setCameraEnabled(bool enabled) async {
    await _room?.localParticipant?.setCameraEnabled(enabled);
    _emit();
  }

  @override
  bool get shareAudioEchoesCall => Platform.isLinux;

  @override
  Future<bool> startScreenShare(BuildContext context, {required bool withAudio}) async {
    final local = _room?.localParticipant;
    if (local == null) return false;
    String? sourceId;
    // On Wayland the desktop's own portal asks what to share; elsewhere we show the choices.
    if (!_isWayland) {
      final source = await showDialog<rtc.DesktopCapturerSource>(
        context: context,
        builder: (_) => lk.ScreenSelectDialog(),
      );
      if (source == null) return false;
      sourceId = source.id;
    }
    await local.setScreenShareEnabled(
      true,
      captureScreenAudio: withAudio,
      screenShareCaptureOptions: lk.ScreenShareCaptureOptions(
        sourceId: sourceId,
        maxFrameRate: 30,
        params: lk.VideoParametersPresets.screenShareH1080FPS30,
      ),
    );
    _emit();
    return true;
  }

  @override
  Future<void> stopScreenShare() async {
    await _room?.localParticipant?.setScreenShareEnabled(false);
    _emit();
  }

  @override
  Future<void> setVolume(String participantId, double volume) async {
    _volumes[participantId] = volume;
    final participant = _room?.remoteParticipants[participantId];
    if (participant == null) return;
    for (final publication in participant.audioTrackPublications) {
      final track = publication.track;
      if (track != null) await _applyVolume(track, volume);
    }
  }

  @override
  Widget video(VoiceVideo video, {bool cover = false, bool mirror = false}) => lk.VideoTrackRenderer(
    video.handle as lk.VideoTrack,
    key: ValueKey(video.id),
    fit: cover ? lk.VideoViewFit.cover : lk.VideoViewFit.contain,
    mirrorMode: mirror ? lk.VideoViewMirrorMode.mirror : lk.VideoViewMirrorMode.off,
  );

  @override
  Future<void> disconnect() async {
    _leaving = true;
    try {
      await _room?.disconnect();
    } finally {
      await _listener?.dispose();
      await _room?.dispose();
      unawaited(_states.close());
    }
  }

  static bool get _isWayland =>
      Platform.isLinux &&
      (Platform.environment['XDG_SESSION_TYPE'] == 'wayland' || Platform.environment.containsKey('WAYLAND_DISPLAY'));

  static Future<void> _applyVolume(lk.Track track, double volume) =>
      rtc.Helper.setVolume(volume, track.mediaStreamTrack);

  void _set(VoiceStatus status) {
    _status = status;
    _emit();
  }

  void _emit() {
    if (_states.isClosed) return;
    final room = _room;
    final local = room?.localParticipant;
    _states.add(
      VoiceRoomState(
        status: _status,
        endedBecause: _endedBecause,
        participants: [
          if (local != null) _participant(local, isLocal: true),
          if (room != null)
            for (final p in room.remoteParticipants.values) _participant(p, isLocal: false),
        ],
      ),
    );
  }

  VoiceParticipant _participant(lk.Participant p, {required bool isLocal}) {
    VoiceVideo? find(lk.TrackSource source) {
      for (final publication in p.videoTrackPublications) {
        final track = publication.track;
        if (publication.source == source && track != null && !publication.muted) {
          return VoiceVideo(publication.sid, track);
        }
      }
      return null;
    }

    return VoiceParticipant(
      id: p.identity,
      name: p.name.isEmpty ? p.identity : p.name,
      speaking: p.isSpeaking,
      muted: p.isMuted,
      isLocal: isLocal,
      camera: find(lk.TrackSource.camera),
      screen: find(lk.TrackSource.screenShareVideo),
      undecryptable: _undecryptable.contains(p.identity),
    );
  }

  static String _describe(lk.DisconnectReason? reason) => switch (reason) {
    lk.DisconnectReason.duplicateIdentity => 'You joined this call from another device',
    lk.DisconnectReason.participantRemoved => 'You were removed from the call',
    lk.DisconnectReason.roomDeleted => 'The call was closed',
    lk.DisconnectReason.serverShutdown => 'The voice server restarted',
    _ => 'Lost the connection to the voice server',
  };
}
