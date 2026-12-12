import 'dart:convert';

import 'package:client/core/token_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fake_realtime.dart';
import 'fake_voice_engine.dart';

export 'fake_voice_engine.dart';

/// A tiny in-memory imitation of the backend, for client tests.
class FakeBackend {
  final users = <String, Map<String, String>>{}; // email -> user
  final tokens = <String, String>{}; // access token -> email
  /// Signed-in devices: refresh token -> (email, access token, device name, session id).
  final sessions = <String, ({String email, String access, String device, String id})>{};
  /// The last password reset code emailed to each address.
  final resetCodes = <String, String>{};
  int refreshCount = 0;
  final servers = <String, Map<String, Object?>>{}; // id -> server JSON
  final members = <String, List<(String userId, String role)>>{}; // serverId -> members in join order
  final channels = <String, List<Map<String, Object?>>>{}; // serverId -> channel JSON in order
  final messages = <String, List<Map<String, Object?>>>{}; // channelId -> message JSON, oldest first
  final online = <String>{}; // user ids
  final voice = <String, List<String>>{}; // voice channel id -> user ids in the call
  bool voiceDisabled = false; // the server has no LiveKit secret
  final voiceKeys = <String, Map<String, Object>>{}; // server id -> {key, keyIndex}
  bool voiceKeyMissing = false; // an old backend that sends no e2ee key

  Map<String, Object> voiceKey(String serverId) =>
      voiceKeys.putIfAbsent(serverId, () => {'key': 'k' * 43, 'keyIndex': 0});

  /// Replaces [serverId]'s call key and announces it, as the backend does when someone leaves.
  void rotateVoiceKey(String serverId) {
    final old = voiceKey(serverId);
    voiceKeys[serverId] = {'key': 'r' * 43, 'keyIndex': (old['keyIndex'] as int) + 1};
    realtime.emit('/topic/servers/$serverId', 'voice.key.rotated', {'serverId': serverId});
  }

  /// Every call engine the app made, newest last.
  final voiceEngines = <FakeVoiceEngine>[];

  FakeVoiceEngine newVoiceEngine() {
    final engine = FakeVoiceEngine(nameOf: (id) => users.values.firstWhere((u) => u['id'] == id)['displayName']!);
    voiceEngines.add(engine);
    return engine;
  }
  final requests = <http.Request>[];

  /// Receives the live events the real server would publish for changes made through [client].
  final realtime = FakeRealtime();

  /// Message timestamps: a fixed start, one second apart.
  DateTime now = DateTime.utc(2026, 12, 8, 12);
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
        final pair = _startSession(user['email']!, body['deviceName'] as String? ?? 'Unknown device');
        return _json(200, {'accessToken': pair.access, 'refreshToken': pair.refresh, 'expiresIn': 900, ..._public(user)});
      case ('POST', '/api/v1/auth/refresh'):
        refreshCount++;
        final session = sessions.remove(body['refreshToken']);
        if (session == null) return _json(401, {'errors': {'session': 'has ended; log in again'}});
        tokens.remove(session.access);
        final access = 'token-${++_ids}';
        final refresh = 'refresh-${++_ids}';
        tokens[access] = session.email;
        sessions[refresh] = (email: session.email, access: access, device: session.device, id: session.id);
        return _json(200, {'accessToken': access, 'refreshToken': refresh, 'expiresIn': 900});
      case ('POST', '/api/v1/auth/logout'):
        final session = sessions.remove(body['refreshToken']);
        if (session != null) tokens.remove(session.access);
        return http.Response('', 204);
      case ('POST', '/api/v1/auth/password-reset'):
        final mail = (body['email'] as String).trim().toLowerCase();
        if (users.containsKey(mail)) resetCodes[mail] = 'ABCD-EFGH-${++_ids}'.padRight(14, 'J');
        return http.Response('', 202);
      case ('POST', '/api/v1/auth/password-reset/confirm'):
        final code = (body['code'] as String).trim().toUpperCase();
        final mail = resetCodes.entries.where((e) => e.value == code).firstOrNull?.key;
        if (mail == null) return _json(400, {'errors': {'code': 'is wrong or has expired'}});
        resetCodes.remove(mail);
        users[mail]!['password'] = body['newPassword'] as String;
        _endSessions(mail, keepAccess: null);
        return http.Response('', 204);
      case ('PUT', '/api/v1/users/me/password'):
        if (email == null) return http.Response('', 401);
        if (users[email]!['password'] != body['currentPassword']) {
          return _json(400, {'errors': {'currentPassword': 'is incorrect'}});
        }
        users[email]!['password'] = body['newPassword'] as String;
        _endSessions(email, keepAccess: auth!.substring(7));
        return http.Response('', 204);
      case ('GET', '/api/v1/sessions'):
        if (email == null) return http.Response('', 401);
        return _json(200, [
          for (final s in sessions.values.where((s) => s.email == email))
            {
              'id': s.id,
              'deviceName': s.device,
              'lastIp': '127.0.0.1',
              'createdAt': now.toIso8601String(),
              'lastUsedAt': now.toIso8601String(),
              'current': s.access == auth!.substring(7),
            },
        ]);
      case ('DELETE', '/api/v1/sessions'):
        if (email == null) return http.Response('', 401);
        _endSessions(email, keepAccess: auth!.substring(7));
        return http.Response('', 204);
      case ('DELETE', final path) when path.startsWith('/api/v1/sessions/'):
        if (email == null) return http.Response('', 401);
        final id = path.substring('/api/v1/sessions/'.length);
        final entry = sessions.entries.where((e) => e.value.id == id && e.value.email == email).firstOrNull;
        if (entry == null) return _json(404, {'errors': {'session': 'not found'}});
        sessions.remove(entry.key);
        tokens.remove(entry.value.access);
        return http.Response('', 204);
      case ('GET', '/api/v1/users/me'):
        if (email == null) return http.Response('', 401);
        return _json(200, _public(users[email]!));
      case ('GET', '/api/v1/ping'):
        if (email == null) return http.Response('', 401);
        return _json(200, {'status': 'ok', 'message': 'pong', 'serverTime': '2026-12-05T00:00:00Z'});
    }

    // Everything below needs a signed-in user.
    if (segments.length < 3 || !['servers', 'invites', 'channels', 'messages'].contains(segments[2])) {
      return http.Response('', 404);
    }
    if (email == null) return http.Response('', 401);
    final me = users[email]!['id']!;
    return _messages(request.method, segments.sublist(2), request.url.queryParameters, body, me) ??
        _servers(request.method, segments.sublist(2), body, me);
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
      case ('PATCH', ['servers', final id, 'members', final userId]):
        if (roleIn(id) == null) return notFound;
        if (roleIn(id) != 'OWNER') return _json(403, {'errors': {'permission': 'only the owner can change roles'}});
        final i = members[id]!.indexWhere((m) => m.$1 == userId);
        if (i < 0) return _json(404, {'errors': {'member': 'not found'}});
        members[id]![i] = (userId, body['role'] as String);
        realtime.emit('/topic/servers/$id', 'members.changed', {'serverId': id});
        return _json(200, {'userId': userId, 'role': body['role']});
      case ('DELETE', ['servers', final id, 'members', final userId]):
        final mine = roleIn(id);
        if (mine == null) return notFound;
        final target = members[id]!.where((m) => m.$1 == userId).firstOrNull?.$2;
        if (target == null) return _json(404, {'errors': {'member': 'not found'}});
        final allowed = mine == 'OWNER' ? target != 'OWNER' : mine == 'ADMIN' && target == 'MEMBER';
        if (!allowed) return _json(403, {'errors': {'permission': 'admins can only remove members'}});
        members[id]!.removeWhere((m) => m.$1 == userId);
        realtime.emit('/topic/servers/$id', 'members.changed', {'serverId': id});
        realtime.emit('/topic/users/$userId', 'server.removed', {'serverId': id});
        return http.Response('', 204);
      case ('PUT', ['servers', final id, 'owner']):
        if (roleIn(id) == null) return notFound;
        if (roleIn(id) != 'OWNER') return forbidden;
        final userId = body['userId'] as String;
        final list = members[id]!;
        for (var i = 0; i < list.length; i++) {
          if (list[i].$1 == me) list[i] = (me, 'ADMIN');
          if (list[i].$1 == userId) list[i] = (userId, 'OWNER');
        }
        servers[id]!['ownerId'] = userId;
        return _json(200, servers[id]!);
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

  /// Message and presence endpoints; null when the path isn't one of them.
  http.Response? _messages(String method, List<String> path, Map<String, String> query, Map<String, dynamic> body, String me) {
    String? serverOfChannel(String channelId) =>
        channels.entries.where((e) => e.value.any((c) => c['id'] == channelId)).map((e) => e.key).firstOrNull;
    bool isMember(String? serverId) => serverId != null && (members[serverId]?.any((m) => m.$1 == me) ?? false);
    final notFound = _json(404, {'errors': {'channel': 'not found'}});

    switch ((method, path)) {
      case ('GET', ['servers', final id, 'presence']):
        if (!isMember(id)) return _json(404, {'errors': {'server': 'not found'}});
        return _json(200, {'online': [for (final (userId, _) in members[id]!) if (online.contains(userId)) userId]});
      case ('GET', ['servers', final id, 'voice']):
        if (!isMember(id)) return _json(404, {'errors': {'server': 'not found'}});
        final ids = {for (final c in channels[id]!) c['id']};
        return _json(200, {
          'channels': {
            for (final e in voice.entries)
              if (ids.contains(e.key) && e.value.isNotEmpty) e.key: e.value,
          },
        });
      case ('POST', ['channels', final channelId, 'voice']):
        final serverId = serverOfChannel(channelId);
        if (!isMember(serverId)) return notFound;
        final channel = channels[serverId]!.firstWhere((c) => c['id'] == channelId);
        if (channel['type'] != 'VOICE') return _json(400, {'errors': {'channel': 'only voice channels can be joined'}});
        if (voiceDisabled) return _json(503, {'errors': {'voice': "isn't set up on this server"}});
        return _json(200, {
          'url': 'ws://voice.test',
          'token': 'lk-$me',
          'room': channelId,
          if (!voiceKeyMissing) 'e2ee': voiceKey(serverId!),
        });
      case ('GET', ['servers', final id, 'voice', 'key']):
        if (!isMember(id)) return _json(404, {'errors': {'server': 'not found'}});
        return _json(200, voiceKey(id));
      case ('GET' || 'POST', ['channels', final channelId, 'messages']):
        final serverId = serverOfChannel(channelId);
        if (!isMember(serverId)) return notFound;
        final channel = channels[serverId]!.firstWhere((c) => c['id'] == channelId);
        if (channel['type'] != 'TEXT') return _json(400, {'errors': {'channel': 'only text channels have messages'}});
        final list = messages.putIfAbsent(channelId, () => []);
        if (method == 'POST') {
          final content = (body['content'] as String? ?? '').trim();
          if (content.isEmpty) return _json(400, {'errors': {'content': 'must not be blank'}});
          final author = users.values.firstWhere((u) => u['id'] == me);
          now = now.add(const Duration(seconds: 1));
          final message = <String, Object?>{
            'id': 'message-${++_ids}',
            'channelId': channelId,
            'author': {'id': me, 'username': author['username'], 'displayName': author['displayName']},
            'content': content,
            'createdAt': now.toIso8601String(),
            'editedAt': null,
          };
          list.add(message);
          realtime.emit('/topic/channels/$channelId', 'message.created', message);
          return _json(201, message);
        }
        final limit = int.tryParse(query['limit'] ?? '') ?? 50;
        var end = list.length;
        if (query['before'] != null) end = list.indexWhere((m) => m['id'] == query['before']);
        if (end < 0) return _json(400, {'errors': {'before': 'is not a message in this channel'}});
        return _json(200, list.sublist((end - limit).clamp(0, end), end));
      case ('PATCH' || 'DELETE', ['messages', final messageId]):
        final entry = messages.entries.where((e) => e.value.any((m) => m['id'] == messageId)).firstOrNull;
        final serverId = entry == null ? null : serverOfChannel(entry.key);
        if (entry == null || !isMember(serverId)) return _json(404, {'errors': {'message': 'not found'}});
        final message = entry.value.firstWhere((m) => m['id'] == messageId);
        final mine = (message['author'] as Map)['id'] == me;
        final role = members[serverId]!.firstWhere((m) => m.$1 == me).$2;
        if (method == 'DELETE') {
          if (!mine && role == 'MEMBER') return _json(403, {'errors': {'permission': 'not allowed'}});
          entry.value.remove(message);
          realtime.emit('/topic/channels/${entry.key}', 'message.deleted', {'id': messageId, 'channelId': entry.key});
          return http.Response('', 204);
        }
        if (!mine) return _json(403, {'errors': {'permission': 'only the author can edit a message'}});
        message['content'] = (body['content'] as String).trim();
        message['editedAt'] = now.add(const Duration(minutes: 1)).toIso8601String();
        realtime.emit('/topic/channels/${entry.key}', 'message.updated', message);
        return _json(200, message);
    }
    return null;
  }

  Map<String, Object?> _channel(String serverId, String name, String type, int position) =>
      {'id': 'channel-${++_ids}', 'serverId': serverId, 'name': name, 'type': type, 'position': position};

  /// Adds [count] messages "m1".."m[count]" by [username] to a channel, without events.
  void seedMessages(String channelId, String username, int count) {
    final author = users.values.firstWhere((u) => u['username'] == username);
    final list = messages.putIfAbsent(channelId, () => []);
    for (var i = 1; i <= count; i++) {
      now = now.add(const Duration(seconds: 1));
      list.add({
        'id': 'message-${++_ids}',
        'channelId': channelId,
        'author': {'id': author['id'], 'username': author['username'], 'displayName': author['displayName']},
        'content': 'm$i',
        'createdAt': now.toIso8601String(),
        'editedAt': null,
      });
    }
  }

  /// Logs [email] in without going through the API; returns the access token.
  String tokenFor(String email) => sessionFor(email).access;

  /// Logs [email] in without going through the API; returns the device's tokens.
  AuthTokens sessionFor(String email, {String device = 'Test device'}) {
    final pair = _startSession(email, device);
    return AuthTokens(pair.access, pair.refresh);
  }

  ({String access, String refresh}) _startSession(String email, String device) {
    final access = 'token-${++_ids}';
    final refresh = 'refresh-${++_ids}';
    tokens[access] = email;
    sessions[refresh] = (email: email, access: access, device: device, id: 'session-${++_ids}');
    return (access: access, refresh: refresh);
  }

  /// Signs out [email]'s devices, all but the one using [keepAccess].
  void _endSessions(String email, {required String? keepAccess}) {
    sessions.removeWhere((_, s) {
      final end = s.email == email && s.access != keepAccess;
      if (end) tokens.remove(s.access);
      return end;
    });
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
