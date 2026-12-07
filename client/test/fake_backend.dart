import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A tiny in-memory imitation of the backend, for client tests.
class FakeBackend {
  final users = <String, Map<String, String>>{}; // email -> user
  final tokens = <String, String>{}; // token -> email
  final servers = <String, Map<String, Object?>>{}; // id -> server JSON
  final members = <String, List<(String userId, String role)>>{}; // serverId -> members in join order
  final channels = <String, List<Map<String, Object?>>>{}; // serverId -> channel JSON in order
  final requests = <http.Request>[];
  bool offline = false;
  int _ids = 0;

  late final client = MockClient((request) async {
    requests.add(request);
    if (offline) throw http.ClientException('Connection refused');

    final body = request.body.isEmpty ? <String, dynamic>{} : jsonDecode(request.body) as Map<String, dynamic>;
    final segments = request.url.pathSegments;
    final auth = request.headers['Authorization'];
    final email = auth != null && auth.startsWith('Bearer ') ? tokens[auth.substring(7)] : null;

    switch ((request.method, request.url.path)) {
      case ('POST', '/api/v1/auth/register'):
        final username = (body['username'] as String).toLowerCase();
        final mail = (body['email'] as String).toLowerCase();
        if (users.values.any((u) => u['username'] == username)) {
          return _json(409, {'errors': {'username': 'is already taken'}});
        }
        if (users.containsKey(mail)) {
          return _json(409, {'errors': {'email': 'is already registered'}});
        }
        users[mail] = {
          'id': 'id-$username',
          'username': username,
          'displayName': (body['displayName'] as String?) ?? body['username'] as String,
          'email': mail,
          'password': body['password'] as String,
        };
        return _json(201, _public(users[mail]!));
      case ('POST', '/api/v1/auth/login'):
        final user = users[(body['email'] as String).toLowerCase()];
        if (user == null || user['password'] != body['password']) {
          return _json(401, {'errors': {'credentials': 'invalid email or password'}});
        }
        final token = 'token-${tokens.length + 1}';
        tokens[token] = user['email']!;
        return _json(200, {'token': token, ..._public(user)});
      case ('GET', '/api/v1/users/me'):
        if (email == null) return http.Response('', 401);
        return _json(200, _public(users[email]!));
      case ('GET', '/api/v1/ping'):
        if (email == null) return http.Response('', 401);
        return _json(200, {'status': 'ok', 'message': 'pong', 'serverTime': '2026-12-05T00:00:00Z'});
    }

    // Everything below needs a signed-in user.
    if (segments.length < 3 || !['servers', 'invites', 'channels'].contains(segments[2])) {
      return http.Response('', 404);
    }
    if (email == null) return http.Response('', 401);
    final me = users[email]!['id']!;
    return _servers(request.method, segments.sublist(2), body, me);
  });

  http.Response _servers(String method, List<String> path, Map<String, dynamic> body, String me) {
    String? roleIn(String serverId) => members[serverId]?.where((m) => m.$1 == me).firstOrNull?.$2;
    final notFound = _json(404, {'errors': {'server': 'not found'}});
    final forbidden = _json(403, {'errors': {'permission': 'only the owner or an admin can do that'}});

    switch ((method, path)) {
      case ('GET', ['servers']):
        return _json(200, [
          for (final e in members.entries)
            if (e.value.any((m) => m.$1 == me)) servers[e.key],
        ]);
      case ('POST', ['servers']):
        final name = (body['name'] as String? ?? '').trim();
        if (name.isEmpty) return _json(400, {'errors': {'name': 'must not be blank'}});
        final id = 'server-${++_ids}';
        servers[id] = {'id': id, 'name': name, 'ownerId': me, 'iconUrl': null, 'inviteCode': 'code-$id'};
        members[id] = [(me, 'OWNER')];
        channels[id] = [_channel(id, 'general', 'TEXT', 0), _channel(id, 'General', 'VOICE', 1)];
        return _json(201, servers[id]!);
      case ('POST', ['invites', final code]):
        final server = servers.values.where((s) => s['inviteCode'] == code).firstOrNull;
        if (server == null) return _json(404, {'errors': {'invite': 'not found'}});
        final id = server['id'] as String;
        if (roleIn(id) == null) members[id]!.add((me, 'MEMBER'));
        return _json(200, server);
      case ('PATCH', ['servers', final id]):
        if (roleIn(id) == null) return notFound;
        if (roleIn(id) == 'MEMBER') return forbidden;
        servers[id]!['name'] = (body['name'] as String).trim();
        return _json(200, servers[id]!);
      case ('DELETE', ['servers', final id]):
        if (roleIn(id) == null) return notFound;
        if (roleIn(id) != 'OWNER') return forbidden;
        servers.remove(id);
        members.remove(id);
        channels.remove(id);
        return http.Response('', 204);
      case ('GET', ['servers', final id, 'members']):
        if (roleIn(id) == null) return notFound;
        return _json(200, [
          for (final (userId, role) in members[id]!)
            {
              'userId': userId,
              'username': users.values.firstWhere((u) => u['id'] == userId)['username'],
              'displayName': users.values.firstWhere((u) => u['id'] == userId)['displayName'],
              'role': role,
            },
        ]);
      case ('DELETE', ['servers', final id, 'members', 'me']):
        if (roleIn(id) == null) return notFound;
        if (roleIn(id) == 'OWNER') {
          return _json(409, {'errors': {'membership': "the owner can't leave; delete the server instead"}});
        }
        members[id]!.removeWhere((m) => m.$1 == me);
        return http.Response('', 204);
      case ('POST', ['servers', final id, 'invite']):
        if (roleIn(id) == null) return notFound;
        if (roleIn(id) == 'MEMBER') return forbidden;
        servers[id]!['inviteCode'] = 'code-$id-${++_ids}';
        return _json(200, servers[id]!);
      case ('GET', ['servers', final id, 'channels']):
        if (roleIn(id) == null) return notFound;
        return _json(200, channels[id]!);
      case ('POST', ['servers', final id, 'channels']):
        if (roleIn(id) == null) return notFound;
        if (roleIn(id) == 'MEMBER') return forbidden;
        final type = body['type'] as String;
        var name = (body['name'] as String).trim();
        if (type == 'TEXT') name = name.toLowerCase().replaceAll(RegExp(r'\s+'), '-');
        final channel = _channel(id, name, type, channels[id]!.length);
        channels[id]!.add(channel);
        return _json(201, channel);
      case ('PATCH' || 'DELETE', ['channels', final channelId]):
        final serverId = channels.entries
            .where((e) => e.value.any((c) => c['id'] == channelId))
            .map((e) => e.key)
            .firstOrNull;
        if (serverId == null || roleIn(serverId) == null) {
          return _json(404, {'errors': {'channel': 'not found'}});
        }
        if (roleIn(serverId) == 'MEMBER') return forbidden;
        final list = channels[serverId]!;
        if (method == 'DELETE') {
          list.removeWhere((c) => c['id'] == channelId);
          return http.Response('', 204);
        }
        final channel = list.firstWhere((c) => c['id'] == channelId);
        var name = (body['name'] as String).trim();
        if (channel['type'] == 'TEXT') name = name.toLowerCase().replaceAll(RegExp(r'\s+'), '-');
        channel['name'] = name;
        return _json(200, channel);
    }
    return http.Response('', 404);
  }

  Map<String, Object?> _channel(String serverId, String name, String type, int position) =>
      {'id': 'channel-${++_ids}', 'serverId': serverId, 'name': name, 'type': type, 'position': position};

  /// Logs [email] in without going through the API; returns the token.
  String tokenFor(String email) {
    final token = 'token-${tokens.length + 1}';
    tokens[token] = email;
    return token;
  }

  void addUser(String username, String email, String password) {
    users[email] = {
      'id': 'id-$username',
      'username': username,
      'displayName': username,
      'email': email,
      'password': password,
    };
  }

  static Map<String, String> _public(Map<String, String> u) =>
      {for (final k in ['id', 'username', 'displayName', 'email']) k: u[k]!};

  static http.Response _json(int status, Object body) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});
}
