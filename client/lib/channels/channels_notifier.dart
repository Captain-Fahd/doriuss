import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_exceptions.dart';
import 'channel_models.dart';
import 'channel_repository.dart';

/// The channels of one server, keyed by server id. autoDispose: fetched fresh
/// whenever a server is opened, and nothing lingers after logout.
final channelsProvider =
    AsyncNotifierProvider.autoDispose.family<ChannelsNotifier, List<Channel>, String>(ChannelsNotifier.new);

class ChannelsNotifier extends AsyncNotifier<List<Channel>> {
  ChannelsNotifier(this.serverId);

  final String serverId;

  ChannelRepository get _repo => ref.read(channelRepositoryProvider);

  @override
  Future<List<Channel>> build() => ref.watch(channelRepositoryProvider).list(serverId);

  /// Refetches without going back to loading. Failures (e.g. the server was just deleted) keep the list.
  Future<void> refresh() async {
    try {
      state = AsyncData(await _repo.list(serverId));
    } on AppException {
      // keep what we have
    }
  }

  Future<Channel> create(String name, ChannelType type) async {
    final channel = await _repo.create(serverId, name, type);
    _update((list) => [...list, channel]);
    return channel;
  }

  Future<void> rename(String channelId, String name) async {
    final channel = await _repo.rename(channelId, name);
    _update((list) => [for (final c in list) c.id == channelId ? channel : c]);
  }

  Future<void> delete(String channelId) async {
    await _repo.delete(channelId);
    _update((list) => list.where((c) => c.id != channelId).toList());
  }

  void _update(List<Channel> Function(List<Channel>) change) {
    final current = state.value;
    if (current != null) state = AsyncData(change(current));
  }
}
