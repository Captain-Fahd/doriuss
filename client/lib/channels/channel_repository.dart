import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import '../core/providers.dart';
import 'channel_models.dart';

final channelRepositoryProvider = Provider<ChannelRepository>(
  (ref) => ChannelRepository(ref.watch(apiClientProvider)),
);

class ChannelRepository {
  ChannelRepository(this._api);

  final ApiClient _api;

  /// In display order.
  Future<List<Channel>> list(String serverId) async =>
      (await _api.getList('/api/v1/servers/$serverId/channels')).map(Channel.fromJson).toList();

  /// Text channel names come back slugged by the server ("Off Topic" -> "off-topic").
  Future<Channel> create(String serverId, String name, ChannelType type) async => Channel.fromJson(
        await _api.post('/api/v1/servers/$serverId/channels', {'name': name.trim(), 'type': type.toJson()}),
      );

  Future<Channel> rename(String channelId, String name) async =>
      Channel.fromJson(await _api.patch('/api/v1/channels/$channelId', {'name': name.trim()}));

  Future<void> delete(String channelId) => _api.delete('/api/v1/channels/$channelId');
}
