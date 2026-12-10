import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import '../core/providers.dart';
import 'voice_engine.dart';

final voiceRepositoryProvider = Provider<VoiceRepository>((ref) => VoiceRepository(ref.watch(apiClientProvider)));

/// Where and how to join a voice channel's call.
class VoiceTicket {
  const VoiceTicket({required this.url, required this.token, required this.key});

  factory VoiceTicket.fromJson(Map<String, dynamic> json) =>
      VoiceTicket(url: json['url'] as String, token: json['token'] as String, key: _key(json['e2ee']));

  final String url;
  final String token;

  /// The call's end-to-end encryption key. A ticket without one is refused: no unencrypted calls.
  final CallKey key;
}

CallKey _key(Object? json) {
  if (json is! Map || json['key'] is! String || json['keyIndex'] is! int || (json['key'] as String).length < 32) {
    throw const FormatException('the server sent no call encryption key');
  }
  return CallKey(key: json['key'] as String, index: json['keyIndex'] as int);
}

class VoiceRepository {
  VoiceRepository(this._api);

  final ApiClient _api;

  Future<VoiceTicket> join(String channelId) async =>
      VoiceTicket.fromJson(await _api.post('/api/v1/channels/$channelId/voice'));

  /// The server's current call key, after it was replaced.
  Future<CallKey> key(String serverId) async => _key(await _api.get('/api/v1/servers/$serverId/voice/key'));

  /// Voice channel id → the user ids in it. Empty channels are left out.
  Future<Map<String, List<String>>> roster(String serverId) async {
    final channels = (await _api.get('/api/v1/servers/$serverId/voice'))['channels'];
    if (channels is! Map) return const {};
    return {
      for (final entry in channels.entries)
        if (entry.value is List) entry.key as String: [for (final id in entry.value as List) id as String],
    };
  }
}
