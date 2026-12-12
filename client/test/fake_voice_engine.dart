import 'dart:async';

import 'package:client/voice/voice_engine.dart';
import 'package:flutter/widgets.dart';

/// A call without WebRTC. The token the fake backend hands out is `lk-<userId>`, which is how
/// it knows who the local participant is. Tests drive everyone else with [addRemote] and friends.
class FakeVoiceEngine implements VoiceEngine {
  FakeVoiceEngine({required this.nameOf});

  final String Function(String userId) nameOf;
  final _states = StreamController<VoiceRoomState>.broadcast(sync: true);

  String? url;
  String? localId;
  var micEnabled = false;
  var disconnected = false;
  var cameraOn = false;
  var sharing = false;

  /// The keys we were given, in order: the join key, then each replacement.
  final keys = <CallKey>[];

  /// Set before sharing to stand for the user cancelling the picker.
  var cancelShare = false;
  var sharedAudio = false;

  @override
  var shareAudioEchoesCall = false;
  Object? failCamera;
  final volumes = <String, double>{};

  /// Set before joining to make the media server unreachable.
  Object? failConnect;

  final _remotes = <String, VoiceParticipant>{};
  final _speaking = <String>{};
  var _status = VoiceStatus.connecting;

  @override
  Stream<VoiceRoomState> get states => _states.stream;

  @override
  Future<void> connect(String url, String token, CallKey key) async {
    if (failConnect != null) throw failConnect!;
    keys.add(key);
    this.url = url;
    localId = token.substring('lk-'.length);
    micEnabled = true;
    _status = VoiceStatus.connected;
    _emit();
  }

  @override
  Future<void> setMicrophoneEnabled(bool enabled) async {
    micEnabled = enabled;
    _emit();
  }

  @override
  Future<void> setKey(CallKey key) async => keys.add(key);

  @override
  Future<void> setCameraEnabled(bool enabled) async {
    if (enabled && failCamera != null) throw failCamera!;
    cameraOn = enabled;
    _emit();
  }

  @override
  Future<bool> startScreenShare(BuildContext context, {required bool withAudio}) async {
    if (cancelShare) return false;
    sharing = true;
    sharedAudio = withAudio;
    _emit();
    return true;
  }

  @override
  Future<void> stopScreenShare() async {
    sharing = false;
    _emit();
  }

  @override
  Widget video(VoiceVideo video, {bool cover = false, bool mirror = false}) =>
      SizedBox.expand(key: Key('video-${video.id}'));

  @override
  Future<void> setVolume(String participantId, double volume) async => volumes[participantId] = volume;

  @override
  Future<void> disconnect() async {
    disconnected = true;
    unawaited(_states.close());
  }

  void addRemote(String userId, {bool muted = false, bool camera = false, bool screen = false}) {
    _remotes[userId] = VoiceParticipant(
      id: userId,
      name: nameOf(userId),
      speaking: false,
      muted: muted,
      isLocal: false,
      camera: camera ? VoiceVideo('cam-$userId', Object()) : null,
      screen: screen ? VoiceVideo('screen-$userId', Object()) : null,
    );
    _emit();
  }

  /// [userId]'s media stops decrypting (they, or we, hold an outdated key).
  void setUndecryptable(String userId, bool value) {
    final r = _remotes[userId]!;
    _remotes[userId] = VoiceParticipant(
      id: r.id,
      name: r.name,
      speaking: r.speaking,
      muted: r.muted,
      isLocal: false,
      camera: r.camera,
      screen: r.screen,
      undecryptable: value,
    );
    _emit();
  }

  void removeRemote(String userId) {
    _remotes.remove(userId);
    _emit();
  }

  void setSpeaking(Set<String> ids) {
    _speaking
      ..clear()
      ..addAll(ids);
    _emit();
  }

  void setStatus(VoiceStatus status) {
    _status = status;
    _emit();
  }

  /// The media server ends the call, e.g. because the same user joined elsewhere.
  void end(String reason) {
    if (_states.isClosed) return;
    _states.add(VoiceRoomState(status: VoiceStatus.disconnected, participants: const [], endedBecause: reason));
  }

  void _emit() {
    if (_states.isClosed) return;
    final local = localId;
    _states.add(
      VoiceRoomState(
        status: _status,
        participants: [
          if (local != null)
            VoiceParticipant(
              id: local,
              name: nameOf(local),
              speaking: _speaking.contains(local),
              muted: !micEnabled,
              isLocal: true,
              camera: cameraOn ? VoiceVideo('cam-$local', Object()) : null,
              screen: sharing ? VoiceVideo('screen-$local', Object()) : null,
            ),
          for (final r in _remotes.values)
            VoiceParticipant(
              id: r.id,
              name: r.name,
              speaking: _speaking.contains(r.id),
              muted: r.muted,
              isLocal: false,
              camera: r.camera,
              screen: r.screen,
              undecryptable: r.undecryptable,
            ),
        ],
      ),
    );
  }
}
