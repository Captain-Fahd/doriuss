import 'dart:convert';

import 'package:client/auth/auth_notifier.dart';
import 'package:client/core/token_storage.dart';
import 'package:client/main.dart';
import 'package:client/realtime/realtime.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_backend.dart';
import 'test_app.dart';

void main() {
  late FakeBackend backend;
  late String serverId;
  late String general;

  /// Alice is signed in and looking at #general of her server "Club", which Bob has joined.
  Future<void> openClub(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = testContainer(backend, InMemoryTokenStorage(backend.sessionFor('alice@example.com')));
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const DoriussApp()));
    await container.read(authProvider.notifier).checkStoredAuth();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Add a server'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('add-server-field')), 'Club');
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await tester.pumpAndSettle();

    serverId = backend.servers.keys.single;
    general = backend.channels[serverId]!.firstWhere((c) => c['name'] == 'general')['id'] as String;
    backend.members[serverId]!.add(('id-bob', 'MEMBER'));
  }

  /// Bob posts through the API, so the fake backend publishes the event like the server would.
  Future<void> bobSays(String content) => backend.client.post(
        Uri.parse('http://test/api/v1/channels/$general/messages'),
        headers: {
          'Authorization': 'Bearer ${backend.tokenFor('bob@example.com')}',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'content': content}),
      );

  setUp(() {
    backend = FakeBackend()
      ..addUser('alice', 'alice@example.com', 'Password123')
      ..addUser('bob', 'bob@example.com', 'Password123');
  });

  testWidgets('an empty channel invites the first message, and Enter sends it', (tester) async {
    await openClub(tester);
    expect(find.textContaining('Nothing has been said yet'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('composer')), 'hello, room');
    expect(backend.realtime.sent, [Topics.typing(general)]);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(find.text('hello, room'), findsOneWidget);
    expect(find.textContaining('Nothing has been said yet'), findsNothing);
    expect(backend.messages[general]!.single['content'], 'hello, room');
    final field = tester.widget<TextField>(find.byKey(const Key('composer')));
    expect(field.controller!.text, isEmpty);
  });

  testWidgets("another member's typing and message appear live", (tester) async {
    await openClub(tester);

    backend.realtime.emit(Topics.channel(general), 'typing', {'userId': 'id-bob', 'displayName': 'bob'});
    await tester.pump();
    expect(find.text('bob is typing'), findsOneWidget);

    await bobSays('hi alice');
    await tester.pumpAndSettle();
    expect(find.text('hi alice'), findsOneWidget);
    expect(find.text('bob is typing'), findsNothing);

    backend.realtime.emit(Topics.channel(general), 'typing', {'userId': 'id-bob', 'displayName': 'bob'});
    await tester.pump();
    expect(find.text('bob is typing'), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
    expect(find.text('bob is typing'), findsNothing);
  });

  testWidgets('the owner deletes a message from its hover actions', (tester) async {
    await openClub(tester);
    await bobSays('delete me');
    await tester.pumpAndSettle();
    final id = backend.messages[general]!.single['id'] as String;

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byKey(Key('message-$id'))));
    await tester.pumpAndSettle();

    // Not her message, so no edit; as the owner she may delete it.
    expect(find.byTooltip('Edit message'), findsNothing);
    await tester.tap(find.byTooltip('Delete message'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete message'));
    await tester.pumpAndSettle();

    expect(find.text('delete me'), findsNothing);
    expect(backend.messages[general], isEmpty);
  });

  testWidgets('a lost connection says so until it is back', (tester) async {
    await openClub(tester);
    expect(find.byKey(const Key('reconnecting')), findsNothing);

    backend.realtime.setStatus(RealtimeStatus.reconnecting);
    await tester.pump();
    expect(find.text('Live updates paused, reconnecting'), findsOneWidget);

    backend.realtime.setStatus(RealtimeStatus.connected);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reconnecting')), findsNothing);
  });

  testWidgets('presence dots and live channel changes', (tester) async {
    backend.online.add('id-alice');
    await openClub(tester);
    expect(find.byKey(const Key('online-id-alice')), findsOneWidget);

    backend.online.add('id-bob'); // what the server reports from now on, and the event that says so
    backend.realtime.emit(Topics.server(serverId), 'presence', {'userId': 'id-bob', 'online': true});
    // Bob's join isn't in Alice's member list until members.changed arrives.
    backend.realtime.emit(Topics.server(serverId), 'members.changed', {'serverId': serverId});
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('online-id-bob')), findsOneWidget);

    backend.channels[serverId]!.add({
      'id': 'channel-new',
      'serverId': serverId,
      'name': 'news',
      'type': 'TEXT',
      'position': 2,
    });
    backend.realtime.emit(Topics.server(serverId), 'channels.changed', {'serverId': serverId});
    await tester.pumpAndSettle();
    expect(find.text('news'), findsOneWidget);
  });
}
