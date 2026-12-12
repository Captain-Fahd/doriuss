import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import '../core/providers.dart';
import 'server_models.dart';

final serverRepositoryProvider = Provider<ServerRepository>(
  (ref) => ServerRepository(ref.watch(apiClientProvider)),
);

/// Server, membership and invite endpoints. Throws the [ApiClient]'s typed
/// exceptions: 404 for servers the user can't see, 403 for owner/admin actions.
class ServerRepository {
  ServerRepository(this._api);

  final ApiClient _api;

  /// The servers the signed-in user belongs to.
  Future<List<Server>> list() async =>
      (await _api.getList('/api/v1/servers')).map(Server.fromJson).toList();

  Future<Server> create(String name) async =>
      Server.fromJson(await _api.post('/api/v1/servers', {'name': name.trim()}));

  Future<Server> rename(String serverId, String name) async =>
      Server.fromJson(await _api.patch('/api/v1/servers/$serverId', {'name': name.trim()}));

  Future<void> delete(String serverId) => _api.delete('/api/v1/servers/$serverId');

  /// Joins the invite's server. Joining one you're already in just returns it.
  Future<Server> join(String inviteCode) async =>
      Server.fromJson(await _api.post('/api/v1/invites/${Uri.encodeComponent(inviteCode.trim())}'));

  Future<void> leave(String serverId) => _api.delete('/api/v1/servers/$serverId/members/me');

  Future<List<Member>> members(String serverId) async =>
      (await _api.getList('/api/v1/servers/$serverId/members')).map(Member.fromJson).toList();

  /// The ids of the members who are online now.
  Future<Set<String>> presence(String serverId) async {
    final online = (await _api.get('/api/v1/servers/$serverId/presence'))['online'];
    return online is List ? online.whereType<String>().toSet() : <String>{};
  }

  /// Makes a member an admin ([MemberRole.admin]) or a plain member again. Owner only.
  Future<void> setRole(String serverId, String userId, MemberRole role) =>
      _api.patch('/api/v1/servers/$serverId/members/$userId', {'role': role.name.toUpperCase()});

  /// Removes someone: the owner may remove anyone else, an admin only plain members.
  Future<void> removeMember(String serverId, String userId) =>
      _api.delete('/api/v1/servers/$serverId/members/$userId');

  /// Hands the server over; the old owner becomes an admin.
  Future<Server> transferOwnership(String serverId, String userId) async =>
      Server.fromJson(await _api.put('/api/v1/servers/$serverId/owner', {'userId': userId}));

  /// New invite code; the old one stops working.
  Future<Server> resetInvite(String serverId) async =>
      Server.fromJson(await _api.post('/api/v1/servers/$serverId/invite'));
}
