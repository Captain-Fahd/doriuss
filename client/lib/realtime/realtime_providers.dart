import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_notifier.dart';
import '../channels/channels_notifier.dart';
import '../core/api_config.dart';
import '../core/providers.dart';
import '../servers/presence_notifier.dart';
import '../servers/servers_notifier.dart';
import 'realtime.dart';

/// The live connection for the signed-in user. A new one per login; closed on logout.
final realtimeProvider = Provider<Realtime>((ref) {
  final userId = ref.watch(currentUserProvider.select((u) => u?.id));
  if (userId == null) return OfflineRealtime();
  final api = ref.watch(apiClientProvider);
  final realtime = StompRealtime(url: websocketUrl(apiBaseUrl), accessToken: api.accessToken);
  unawaited(realtime.start());
  ref.onDispose(realtime.dispose);
  return realtime;
});

/// The connection's state, for showing when live updates are paused.
final realtimeStatusProvider = NotifierProvider<RealtimeStatusNotifier, RealtimeStatus>(RealtimeStatusNotifier.new);

class RealtimeStatusNotifier extends Notifier<RealtimeStatus> {
  @override
  RealtimeStatus build() {
    final realtime = ref.watch(realtimeProvider);
    final sub = realtime.statusChanges.listen((s) => state = s);
    ref.onDispose(sub.cancel);
    return realtime.status;
  }
}

/// A server the signed-in user was just removed from, for the shell to leave it and say so.
class ServerRemoval {
  const ServerRemoval(this.serverId, this.serverName);
  final String serverId;
  final String serverName;
}

final serverRemovalProvider = NotifierProvider<ServerRemovalNotifier, ServerRemoval?>(ServerRemovalNotifier.new);

class ServerRemovalNotifier extends Notifier<ServerRemoval?> {
  @override
  ServerRemoval? build() => null;

  void removed(ServerRemoval removal) => state = removal;
}

/// Events for the signed-in user alone: being removed from a server.
final userLiveUpdatesProvider = Provider<void>((ref) {
  final realtime = ref.watch(realtimeProvider);
  final userId = ref.watch(currentUserProvider.select((u) => u?.id));
  if (userId == null) return;
  final sub = realtime.events(Topics.user(userId)).listen((event) {
    if (event.type != 'server.removed') return;
    final serverId = event.data['serverId'];
    if (serverId is! String) return;
    final name = ref.read(serverProvider(serverId))?.name ?? 'a server';
    ref.read(serverRemovalProvider.notifier).removed(ServerRemoval(serverId, name));
    ref.read(serversProvider.notifier).refresh();
  });
  ref.onDispose(sub.cancel);
});

/// Listens to every server the user is in and refreshes what another member changed:
/// the server list, a server's channels, or its members. Watched by the signed-in shell.
final serverLiveUpdatesProvider = Provider<void>((ref) {
  ref.watch(userLiveUpdatesProvider);
  final realtime = ref.watch(realtimeProvider);
  // A string key, so the subscriptions are only rebuilt when the set of servers changes.
  final key = ref.watch(serversProvider.select((s) => (s.value ?? const []).map((s) => s.id).join(',')));
  final serverIds = key.isEmpty ? const <String>[] : key.split(',');

  final subs = [
    for (final serverId in serverIds)
      realtime.events(Topics.server(serverId)).listen((event) => _onServerEvent(ref, serverId, event)),
  ];
  ref.onDispose(() {
    for (final sub in subs) {
      sub.cancel();
    }
  });
});

void _onServerEvent(Ref ref, String serverId, RealtimeEvent event) {
  switch (event.type) {
    case 'channels.changed':
      if (ref.read(channelsProvider(serverId).exists)) ref.read(channelsProvider(serverId).notifier).refresh();
    case 'members.changed':
      // Also covers leaving on another device: our own server list drops it.
      ref.invalidate(membersProvider(serverId));
      if (ref.read(presenceProvider(serverId).exists)) ref.read(presenceProvider(serverId).notifier).refresh();
      ref.read(serversProvider.notifier).refresh();
    case 'server.updated' || 'server.deleted':
      ref.read(serversProvider.notifier).refresh();
  }
}
