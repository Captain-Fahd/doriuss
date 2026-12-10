import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import '../core/providers.dart';

final voiceRepositoryProvider = Provider<VoiceRepository>((ref) => VoiceRepository(ref.watch(apiClientProvider)));

/// Where and how to join a voice channel's call.
class VoiceTicket {
  const VoiceTicket({required this.url, required this.token});

  factory VoiceTicket.fromJson(Map<String, dynamic> json) =>
      VoiceTicket(url: json['url'] as String, token: json['token'] as String);

  final String url;
  final String token;
}

class VoiceRepository {
  VoiceRepository(this._api);

  final ApiClient _api;

  Future<VoiceTicket> join(String channelId) async =>
      VoiceTicket.fromJson(await _api.post('/api/v1/channels/$channelId/voice'));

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
