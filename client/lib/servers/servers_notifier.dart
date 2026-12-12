import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_notifier.dart';
import '../core/api_exceptions.dart';
import 'server_models.dart';
import 'server_repository.dart';

/// The signed-in user's servers, in join order. Refetched whenever the user
/// changes (login/logout), so one account never sees another's list.
///
/// Mutations throw the repository's [AppException]s so the dialog that called
/// them can show the error inline; on success the list is updated in place.
final serversProvider = AsyncNotifierProvider<ServersNotifier, List<Server>>(ServersNotifier.new);

class ServersNotifier extends AsyncNotifier<List<Server>> {
  ServerRepository get _repo => ref.read(serverRepositoryProvider);

  @override
  Future<List<Server>> build() async {
    final userId = ref.watch(currentUserProvider.select((u) => u?.id));
    if (userId == null) return const [];
    return ref.watch(serverRepositoryProvider).list();
  }

  /// Refetches without going back to loading, e.g. after another member changed something.
  /// Failures keep the current list; the next change or visit tries again.
  Future<void> refresh() async {
    if (ref.read(currentUserProvider) == null) return;
    try {
      state = AsyncData(await _repo.list());
    } on AppException {
      // keep what we have
    }
  }

  Future<Server> create(String name) async {
    final server = await _repo.create(name);
    _update((list) => [...list, server]);
    return server;
  }

  Future<Server> join(String inviteCode) async {
    final server = await _repo.join(inviteCode);
    _update((list) => list.any((s) => s.id == server.id) ? list : [...list, server]);
    return server;
  }

  Future<void> rename(String serverId, String name) async {
    _replace(await _repo.rename(serverId, name));
  }

  Future<void> resetInvite(String serverId) async {
    _replace(await _repo.resetInvite(serverId));
  }

  Future<void> transferOwnership(String serverId, String userId) async {
    _replace(await _repo.transferOwnership(serverId, userId));
  }

  Future<void> leave(String serverId) async {
    await _repo.leave(serverId);
    _update((list) => list.where((s) => s.id != serverId).toList());
  }

  Future<void> delete(String serverId) async {
    await _repo.delete(serverId);
    _update((list) => list.where((s) => s.id != serverId).toList());
  }

  void _replace(Server server) =>
      _update((list) => [for (final s in list) s.id == server.id ? server : s]);

  void _update(List<Server> Function(List<Server>) change) {
    final current = state.value;
    if (current != null) state = AsyncData(change(current));
  }
}

/// One server from the list, or null if the user isn't in it (left, deleted, bad link).
final serverProvider = Provider.family<Server?, String>((ref, serverId) {
  final servers = ref.watch(serversProvider).value ?? const [];
  return servers.where((s) => s.id == serverId).firstOrNull;
});

/// A server's members. autoDispose: refetched each time the server is opened.
final membersProvider = FutureProvider.autoDispose.family<List<Member>, String>(
  (ref, serverId) => ref.watch(serverRepositoryProvider).members(serverId),
);

/// The signed-in user's role in a server, or null if they aren't in it.
///
/// Read from the member list (refetched on members.changed, so promotions show up live); until
/// that has loaded, the owner is known from the server itself and everyone else counts as a member.
final myRoleProvider = Provider.family<MemberRole?, String>((ref, serverId) {
  final server = ref.watch(serverProvider(serverId));
  final userId = ref.watch(currentUserProvider)?.id;
  if (server == null || userId == null) return null;
  final members = ref.watch(membersProvider(serverId)).value;
  final mine = members?.where((m) => m.userId == userId).firstOrNull;
  if (mine != null) return mine.role;
  return server.ownerId == userId ? MemberRole.owner : MemberRole.member;
});

/// Whether the signed-in user may rename the server, manage its channels and remove members.
final canManageServerProvider = Provider.family<bool, String>(
  (ref, serverId) => ref.watch(myRoleProvider(serverId))?.canManageServer ?? false,
);

/// Owner-only actions: deleting the server, changing roles, handing it over.
final isOwnerProvider = Provider.family<bool, String>(
  (ref, serverId) => ref.watch(myRoleProvider(serverId)) == MemberRole.owner,
);
