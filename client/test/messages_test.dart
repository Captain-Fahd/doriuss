import 'package:client/auth/auth_notifier.dart';
import 'package:client/core/token_storage.dart';
import 'package:client/messages/message_models.dart';
import 'package:client/messages/messages_notifier.dart';
import 'package:client/messages/time_format.dart';
import 'package:client/messages/typing_notifier.dart';
import 'package:client/realtime/realtime.dart';
import 'package:client/servers/presence_notifier.dart';
import 'package:client/servers/servers_notifier.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_backend.dart';
import 'test_app.dart';

void main() {
  late FakeBackend backend;

  Future<ProviderContainer> signedIn(String email) async {
    final container = testContainer(backend, InMemoryTokenStorage(backend.sessionFor(email)));
    await container.read(authProvider.notifier).checkStoredAuth();
    return container;
  }

  /// Alice's server with Bob in it; returns the #general channel id.
  Future<(String serverId, String channelId)> clubWithBob(ProviderContainer alice, ProviderContainer bob) async {
    final server = await alice.read(serversProvider.notifier).create('Club');
    await bob.read(serversProvider.notifier).join(server.inviteCode);
    final general = backend.channels[server.id]!.firstWhere((c) => c['name'] == 'general')['id'] as String;
    return (server.id, general);
  }

  /// Reads an autoDispose provider and keeps it alive for the rest of the test.
  Future<MessagesState> messages(ProviderContainer c, String channelId) async {
    c.listen(messagesProvider(channelId), (_, _) {});
    return c.read(messagesProvider(channelId).future);
  }

  List<String> contents(ProviderContainer c, String channelId) =>
      c.read(messagesProvider(channelId)).value!.messages.map((m) => m.content).toList();

  setUp(() {
    backend = FakeBackend()
      ..addUser('alice', 'alice@example.com', 'Password123')
      ..addUser('bob', 'bob@example.com', 'Password123');
  });

  test('history loads, then live events add, edit and remove messages', () async {
    final alice = await signedIn('alice@example.com');
    final bob = await signedIn('bob@example.com');
    final (_, general) = await clubWithBob(alice, bob);
    await alice.read(messagesProvider(general).notifier).send('before bob looked');

    final initial = await messages(bob, general);
    expect(initial.messages.map((m) => m.content), ['before bob looked']);
    expect(initial.hasOlder, isFalse);

    await messages(alice, general);
    await alice.read(messagesProvider(general).notifier).send('hi bob');
    expect(contents(bob, general), ['before bob looked', 'hi bob']);

    final id = bob.read(messagesProvider(general)).value!.messages.last.id;
    await alice.read(messagesProvider(general).notifier).edit(id, 'hi Bob');
    final edited = bob.read(messagesProvider(general)).value!.messages.last;
    expect(edited.content, 'hi Bob');
    expect(edited.editedAt, isNotNull);

    await alice.read(messagesProvider(general).notifier).delete(id);
    expect(contents(bob, general), ['before bob looked']);
  });

  test('a sent message shows once, even when its live event beats the response', () async {
    final alice = await signedIn('alice@example.com');
    final bob = await signedIn('bob@example.com');
    final (_, general) = await clubWithBob(alice, bob);
    await messages(alice, general);

    // FakeBackend publishes the event before it answers the POST, like a fast server can.
    final sending = alice.read(messagesProvider(general).notifier).send('  hello  ');
    final optimistic = alice.read(messagesProvider(general)).value!.messages.single;
    expect(optimistic.content, 'hello');
    expect(optimistic.sendState, SendState.sending);

    await sending;
    final sent = alice.read(messagesProvider(general)).value!.messages.single;
    expect(sent.sendState, SendState.sent);
    expect(sent.id, startsWith('message-'));
  });

  test('a failed send can be retried or discarded', () async {
    final alice = await signedIn('alice@example.com');
    final bob = await signedIn('bob@example.com');
    final (_, general) = await clubWithBob(alice, bob);
    await messages(alice, general);
    final notifier = alice.read(messagesProvider(general).notifier);

    backend.offline = true;
    await notifier.send('first');
    await notifier.send('second');
    final failed = alice.read(messagesProvider(general)).value!.messages;
    expect(failed.map((m) => m.sendState), [SendState.failed, SendState.failed]);

    backend.offline = false;
    await notifier.retry(failed.first.id);
    notifier.discard(failed.last.id);

    final after = alice.read(messagesProvider(general)).value!.messages;
    expect(after.map((m) => (m.content, m.sendState)), [('first', SendState.sent)]);
    expect(backend.messages[general]!.map((m) => m['content']), ['first']);
  });

  test('older pages load until the start of the channel', () async {
    final alice = await signedIn('alice@example.com');
    final bob = await signedIn('bob@example.com');
    final (_, general) = await clubWithBob(alice, bob);
    backend.seedMessages(general, 'alice', 120);

    final first = await messages(bob, general);
    expect(first.messages, hasLength(50));
    expect(first.messages.first.content, 'm71');
    expect(first.hasOlder, isTrue);

    await bob.read(messagesProvider(general).notifier).loadOlder();
    expect(contents(bob, general).first, 'm21');

    await bob.read(messagesProvider(general).notifier).loadOlder();
    final all = bob.read(messagesProvider(general)).value!;
    expect(all.messages, hasLength(120));
    expect(all.messages.first.content, 'm1');
    expect(all.messages.last.content, 'm120');
    expect(all.hasOlder, isFalse);
  });

  test('reconnecting fetches what was missed', () async {
    final alice = await signedIn('alice@example.com');
    final bob = await signedIn('bob@example.com');
    final (_, general) = await clubWithBob(alice, bob);
    await messages(bob, general);

    // Saved while Bob's connection was down: no event reaches him.
    backend.messages[general]!.add({
      'id': 'missed-1',
      'channelId': general,
      'author': {'id': 'id-alice', 'username': 'alice', 'displayName': 'alice'},
      'content': 'you missed this',
      'createdAt': '2026-12-08T13:00:00Z',
      'editedAt': null,
    });
    backend.realtime.setStatus(RealtimeStatus.reconnecting);
    backend.realtime.setStatus(RealtimeStatus.connected);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(contents(bob, general), ['you missed this']);
  });

  test('typing shows other people, not me, and ends when they send', () async {
    final alice = await signedIn('alice@example.com');
    final bob = await signedIn('bob@example.com');
    final (_, general) = await clubWithBob(alice, bob);
    bob.listen(typingProvider(general), (_, _) {});
    final topic = Topics.channel(general);

    backend.realtime.emit(topic, 'typing', {'userId': 'id-bob', 'displayName': 'bob'});
    expect(bob.read(typingProvider(general)), isEmpty);

    backend.realtime.emit(topic, 'typing', {'userId': 'id-alice', 'displayName': 'Alice'});
    expect(describeTyping(bob.read(typingProvider(general))), 'Alice is typing');

    await messages(alice, general);
    await alice.read(messagesProvider(general).notifier).send('done');
    expect(bob.read(typingProvider(general)), isEmpty);
  });

  test('describeTyping names up to three people', () {
    TypingUser u(String name) => TypingUser(userId: name, displayName: name);
    expect(describeTyping([]), isNull);
    expect(describeTyping([u('A'), u('B')]), 'A and B are typing');
    expect(describeTyping([u('A'), u('B'), u('C')]), 'A, B and C are typing');
    expect(describeTyping([u('A'), u('B'), u('C'), u('D')]), 'Several people are typing');
  });

  test('presence starts from the server and follows presence events', () async {
    final alice = await signedIn('alice@example.com');
    final bob = await signedIn('bob@example.com');
    final (serverId, _) = await clubWithBob(alice, bob);
    backend.online.add('id-alice');

    alice.listen(presenceProvider(serverId), (_, _) {});
    expect(await alice.read(presenceProvider(serverId).future), {'id-alice'});

    backend.realtime.emit(Topics.server(serverId), 'presence', {'userId': 'id-bob', 'online': true});
    expect(alice.read(presenceProvider(serverId)).value, {'id-alice', 'id-bob'});

    backend.realtime.emit(Topics.server(serverId), 'presence', {'userId': 'id-alice', 'online': false});
    expect(alice.read(presenceProvider(serverId)).value, {'id-bob'});
  });

  test('day labels', () {
    final now = DateTime(2026, 12, 8, 15);
    expect(formatDay(DateTime(2026, 12, 8, 1), now: now), 'Today');
    expect(formatDay(DateTime(2026, 12, 7, 23), now: now), 'Yesterday');
    expect(formatDay(DateTime(2026, 12, 1), now: now), 'Tuesday 1 December');
    expect(formatDay(DateTime(2025, 12, 1), now: now), 'Monday 1 December 2025');
    expect(formatTime(DateTime(2026, 12, 8, 9, 5)), '09:05');
  });
}
