import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import '../core/providers.dart';
import 'message_models.dart';

final messageRepositoryProvider = Provider<MessageRepository>(
  (ref) => MessageRepository(ref.watch(apiClientProvider)),
);

class MessageRepository {
  MessageRepository(this._api);

  final ApiClient _api;

  /// Up to [limit] messages, oldest first: the newest ones, or those just older than [before].
  Future<List<ChatMessage>> history(String channelId, {String? before, int limit = 50}) async {
    final query = {'limit': '$limit', 'before': ?before};
    final path = Uri(path: '/api/v1/channels/$channelId/messages', queryParameters: query).toString();
    return (await _api.getList(path)).map(ChatMessage.fromJson).toList();
  }

  Future<ChatMessage> send(String channelId, String content) async =>
      ChatMessage.fromJson(await _api.post('/api/v1/channels/$channelId/messages', {'content': content}));

  Future<ChatMessage> edit(String messageId, String content) async =>
      ChatMessage.fromJson(await _api.patch('/api/v1/messages/$messageId', {'content': content}));

  Future<void> delete(String messageId) => _api.delete('/api/v1/messages/$messageId');
}
