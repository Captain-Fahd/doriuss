import 'package:client/auth/auth_notifier.dart';
import 'package:client/channels/channel_models.dart';
import 'package:client/channels/channels_notifier.dart';
import 'package:client/core/api_exceptions.dart';
import 'package:client/core/error_text.dart';
import 'package:client/core/token_storage.dart';
import 'package:client/servers/server_models.dart';
import 'package:client/servers/servers_notifier.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_backend.dart';
import 'test_app.dart';

void main() {
  late FakeBackend backend;

  /// A container signed in as [email].
  Future<ProviderContainer> signedIn(String email) async {
    final container = testContainer(backend, InMemoryTokenStorage(backend.sessionFor(email)));
    await container.read(authProvider.notifier).checkStoredAuth();
    return container;
  }

  setUp(() {
    backend = FakeBackend()
      ..addUser('alice', 'alice@example.com', 'Password123')
      ..addUser('bob', 'bob@example.com', 'Password123');
  });

  test('servers are empty while signed out', () async {
    final container = testContainer(backend, InMemoryTokenStorage());
    await container.read(authProvider.notifier).checkStoredAuth();

    expect(await container.read(serversProvider.future), isEmpty);
    expect(backend.requests.where((r) => r.url.path == '/api/v1/servers'), isEmpty);
  });

  test('create adds the server and makes the creator its manager', () async {
    final alice = await signedIn('alice@example.com');
    await alice.read(serversProvider.future);

    final server = await alice.read(serversProvider.notifier).create('  Study Group ');

    expect(server.name, 'Study Group');
    expect(server.initials, 'SG');
    expect(alice.read(serversProvider).value, [server]);
    expect(alice.read(canManageServerProvider(server.id)), isTrue);
  });

  test('join by invite, then leave', () async {
    final alice = await signedIn('alice@example.com');
    await alice.read(serversProvider.future);
    final server = await alice.read(serversProvider.notifier).create('Club');

    final bob = await signedIn('bob@example.com');
    await bob.read(serversProvider.future);
    final joined = await bob.read(serversProvider.notifier).join(' ${server.inviteCode} ');

    expect(joined.id, server.id);
    expect(bob.read(serverProvider(server.id)), isNotNull);
    expect(bob.read(canManageServerProvider(server.id)), isFalse);
    final members = await bob.read(membersProvider(server.id).future);
    expect([for (final m in members) (m.username, m.role)], [('alice', MemberRole.owner), ('bob', MemberRole.member)]);

    await bob.read(serversProvider.notifier).leave(server.id);
    expect(bob.read(serverProvider(server.id)), isNull);
  });

  test('a bad invite code throws a readable 404', () async {
    final bob = await signedIn('bob@example.com');
    await bob.read(serversProvider.future);

    final error = await bob.read(serversProvider.notifier).join('nope').then<Object?>((_) => null, onError: (e) => e);

    expect(error, isA<ApiException>().having((e) => e.statusCode, 'statusCode', 404));
    expect(describeError(error!), 'Invite not found.');
    expect(bob.read(serversProvider).value, isEmpty);
  });

  test('the owner cannot leave', () async {
    final alice = await signedIn('alice@example.com');
    await alice.read(serversProvider.future);
    final server = await alice.read(serversProvider.notifier).create('Club');

    final error =
        await alice.read(serversProvider.notifier).leave(server.id).then<Object?>((_) => null, onError: (e) => e);

    expect(describeError(error!), "The owner can't leave; delete the server instead.");
    expect(alice.read(serverProvider(server.id)), isNotNull);
  });

  test('rename, reset invite and delete update the list in place', () async {
    final alice = await signedIn('alice@example.com');
    await alice.read(serversProvider.future);
    final servers = alice.read(serversProvider.notifier);
    final server = await servers.create('Club');

    await servers.rename(server.id, 'Renamed');
    await servers.resetInvite(server.id);
    final updated = alice.read(serverProvider(server.id))!;
    expect(updated.name, 'Renamed');
    expect(updated.inviteCode, isNot(server.inviteCode));

    await servers.delete(server.id);
    expect(alice.read(serversProvider).value, isEmpty);
  });

  test('channels: defaults, create, rename and delete', () async {
    final alice = await signedIn('alice@example.com');
    await alice.read(serversProvider.future);
    final server = await alice.read(serversProvider.notifier).create('Club');
    // autoDispose: keep it alive for the test, as a watching widget would.
    alice.listen(channelsProvider(server.id), (_, _) {});

    final defaults = await alice.read(channelsProvider(server.id).future);
    expect([for (final c in defaults) (c.name, c.type)], [('general', ChannelType.text), ('General', ChannelType.voice)]);

    final channels = alice.read(channelsProvider(server.id).notifier);
    final created = await channels.create('Off Topic', ChannelType.text);
    expect(created.name, 'off-topic');
    await channels.rename(created.id, 'Memes');
    await channels.delete(defaults.first.id);

    expect([for (final c in alice.read(channelsProvider(server.id)).value!) c.name], ['General', 'memes']);
  });

  test("switching user refetches, so one account never sees another's servers", () async {
    final container = testContainer(backend, InMemoryTokenStorage());
    await container.read(authProvider.notifier).checkStoredAuth();
    container.listen(serversProvider, (_, _) {});

    await container.read(authProvider.notifier).login('alice@example.com', 'Password123');
    await container.read(serversProvider.notifier).create('Alice only');
    expect(container.read(serversProvider).value, hasLength(1));

    await container.read(authProvider.notifier).logout();
    await container.read(authProvider.notifier).login('bob@example.com', 'Password123');

    expect(await container.read(serversProvider.future), isEmpty);
  });
}
