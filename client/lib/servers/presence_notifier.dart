import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_exceptions.dart';
import '../realtime/realtime.dart';
import '../realtime/realtime_providers.dart';
import 'server_repository.dart';

/// The ids of a server's members who are online. Fetched once, then kept current by
/// presence events; refetched after a reconnect, since events may have been missed.
final presenceProvider =
    AsyncNotifierProvider.autoDispose.family<PresenceNotifier, Set<String>, String>(PresenceNotifier.new);

class PresenceNotifier extends AsyncNotifier<Set<String>> {
  PresenceNotifier(this.serverId);

  final String serverId;

  @override
  Future<Set<String>> build() async {
    final realtime = ref.watch(realtimeProvider);
    final events = realtime.events(Topics.server(serverId)).listen(_onEvent);
    final reconnects = realtime.statusChanges.where((s) => s == RealtimeStatus.connected).listen((_) => refresh());
    ref.onDispose(() {
      events.cancel();
      reconnects.cancel();
    });
    return ref.watch(serverRepositoryProvider).presence(serverId);
  }

  Future<void> refresh() async {
    try {
      state = AsyncData(await ref.read(serverRepositoryProvider).presence(serverId));
    } on AppException {
      // keep what we have
    }
  }

  void _onEvent(RealtimeEvent event) {
    final current = state.value;
    if (event.type != 'presence' || current == null) return;
    final userId = event.data['userId'];
    if (userId is! String) return;
    final online = event.data['online'] == true;
    state = AsyncData(online ? {...current, userId} : ({...current}..remove(userId)));
  }
}
