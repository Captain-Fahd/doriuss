import 'package:client/auth/auth_notifier.dart';
import 'package:client/core/brand.dart';
import 'package:client/core/token_storage.dart';
import 'package:client/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_backend.dart';
import 'test_app.dart';

/// The number shown next to "Members" in the member list.
String? memberCount(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('member-count'))).data;

void main() {
  late FakeBackend backend;

  Future<void> pumpSignedIn(WidgetTester tester, String email, {Size size = const Size(1280, 800)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = testContainer(backend, InMemoryTokenStorage(backend.tokenFor(email)));
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const DoriussApp()));
    await container.read(authProvider.notifier).checkStoredAuth();
    await tester.pumpAndSettle();
  }

  Future<void> addServer(WidgetTester tester, {required bool join, required String text}) async {
    await tester.tap(find.byTooltip('Add a server'));
    await tester.pumpAndSettle();
    if (join) {
      await tester.tap(find.text('Join').first);
      await tester.pumpAndSettle();
    }
    await tester.enterText(find.byKey(const Key('add-server-field')), text);
    await tester.tap(find.widgetWithText(FilledButton, join ? 'Join' : 'Create'));
    await tester.pumpAndSettle();
  }

  setUp(() {
    backend = FakeBackend()
      ..addUser('alice', 'alice@example.com', 'Password123')
      ..addUser('bob', 'bob@example.com', 'Password123');
  });

  testWidgets('create a server, land in #general, add a channel', (tester) async {
    await pumpSignedIn(tester, 'alice@example.com');
    expect(find.text('alice · @alice'), findsOneWidget);

    await addServer(tester, join: false, text: 'Study Group');

    expect(find.byKey(const Key('server-name')), findsOneWidget);
    expect(find.text('Study Group'), findsOneWidget);
    expect(find.text('#general'), findsOneWidget);
    expect(memberCount(tester), '1'); // wide window shows the member list

    await tester.tap(find.byTooltip('Create channel').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('channel-name-field')), 'Off Topic');
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await tester.pumpAndSettle();

    expect(find.text('#off-topic'), findsOneWidget);
    expect(find.text('off-topic'), findsNWidgets(2)); // sidebar + header
  });

  testWidgets('clicking a channel and the Home button navigate', (tester) async {
    await pumpSignedIn(tester, 'alice@example.com');
    await addServer(tester, join: false, text: 'Club');

    await tester.tap(find.text('General')); // the voice channel
    await tester.pumpAndSettle();
    expect(find.textContaining("Voice chat isn't available yet"), findsOneWidget);

    await tester.tap(find.byTooltip('Home'));
    await tester.pumpAndSettle();
    expect(find.text('alice · @alice'), findsOneWidget);
  });

  testWidgets('a member joins by invite and sees no manage controls', (tester) async {
    backend.tokenFor('alice@example.com');
    final server = (await _createServerAs(backend, 'alice@example.com', 'Club'));

    await pumpSignedIn(tester, 'bob@example.com');
    await addServer(tester, join: true, text: 'wrong-code');
    expect(find.text('Invite not found.'), findsOneWidget); // dialog stays open with the error

    await tester.enterText(find.byKey(const Key('add-server-field')), server['inviteCode'] as String);
    await tester.tap(find.widgetWithText(FilledButton, 'Join'));
    await tester.pumpAndSettle();

    expect(find.text('#general'), findsOneWidget);
    expect(memberCount(tester), '2');
    expect(find.byTooltip('Create channel'), findsNothing);
    expect(find.byTooltip('Channel options'), findsNothing);

    await tester.tap(find.byKey(const Key('server-name')));
    await tester.pumpAndSettle();
    expect(find.text('Rename server'), findsNothing);
    await tester.tap(find.text('Leave server'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Leave server'));
    await tester.pumpAndSettle();

    expect(find.text('bob · @bob'), findsOneWidget);
    expect(find.byTooltip('Club'), findsNothing);
  });

  testWidgets('invite dialog shows the code', (tester) async {
    await pumpSignedIn(tester, 'alice@example.com');
    await addServer(tester, join: false, text: 'Club');

    await tester.tap(find.byKey(const Key('server-name')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Invite people'));
    await tester.pumpAndSettle();

    final code = backend.servers.values.single['inviteCode'] as String;
    expect(tester.widget<Keycaps>(find.byKey(const Key('invite-code'))).code, code);
  });

  testWidgets('narrow windows put the server rail and channels in a drawer', (tester) async {
    await pumpSignedIn(tester, 'alice@example.com', size: const Size(400, 800));
    expect(find.byTooltip('Add a server'), findsNothing);

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await addServer(tester, join: false, text: 'Club');

    expect(find.text('#general'), findsOneWidget);
    expect(find.widgetWithText(AppBar, 'Club'), findsOneWidget);
    expect(find.byKey(const Key('member-count')), findsNothing);
  });

  testWidgets('an unknown server id shows a way back home', (tester) async {
    await pumpSignedIn(tester, 'alice@example.com');
    final router = tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig!;
    (router as dynamic).go('/servers/does-not-exist');
    await tester.pumpAndSettle();

    expect(find.text("This server isn't available"), findsOneWidget);
    await tester.tap(find.text('Back to home'));
    await tester.pumpAndSettle();
    expect(find.text('alice · @alice'), findsOneWidget);
  });
}

/// Creates a server straight through the fake API, outside the widget tree.
Future<Map<String, Object?>> _createServerAs(FakeBackend backend, String email, String name) async {
  final token = backend.tokenFor(email);
  await backend.client.post(
    Uri.parse('http://test/api/v1/servers'),
    headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
    body: '{"name": "$name"}',
  );
  return backend.servers.values.last;
}
