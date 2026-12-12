import 'package:client/auth/auth_notifier.dart';
import 'package:client/core/token_storage.dart';
import 'package:client/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_backend.dart';
import 'test_app.dart';

String? memberCount(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('member-count'))).data;

void main() {
  late FakeBackend backend;

  Future<void> pumpApp(WidgetTester tester, {String? email}) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final storage = InMemoryTokenStorage(email == null ? null : backend.sessionFor(email, device: 'Laptop'));
    final container = testContainer(backend, storage);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const DoriussApp()));
    await container.read(authProvider.notifier).checkStoredAuth();
    await tester.pumpAndSettle();
  }

  /// Alice's server "Club", with the given (userId, role) members after her.
  String seedServer(List<(String, String)> others) {
    const id = 'server-club';
    backend.servers[id] = {'id': id, 'name': 'Club', 'ownerId': 'id-alice', 'iconUrl': null, 'inviteCode': 'code-club'};
    backend.members[id] = [('id-alice', 'OWNER'), ...others];
    backend.channels[id] = [
      {'id': 'channel-general', 'serverId': id, 'name': 'general', 'type': 'TEXT', 'position': 0},
    ];
    return id;
  }

  Future<void> openServer(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Club'));
    await tester.pumpAndSettle();
  }

  Future<void> memberAction(WidgetTester tester, String userId, String action) async {
    await tester.tap(find.byKey(Key('member-menu-$userId')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(action).last);
    await tester.pumpAndSettle();
  }

  setUp(() {
    backend = FakeBackend()
      ..addUser('alice', 'alice@example.com', 'Password123')
      ..addUser('bob', 'bob@example.com', 'Password123')
      ..addUser('carol', 'carol@example.com', 'Password123');
  });

  testWidgets('the owner makes a member an admin, then removes them', (tester) async {
    final server = seedServer([('id-bob', 'MEMBER')]);
    await pumpApp(tester, email: 'alice@example.com');
    await openServer(tester);
    expect(memberCount(tester), '2');
    expect(find.byKey(const Key('role-id-bob')), findsNothing);

    await memberAction(tester, 'id-bob', 'Make admin');
    expect(backend.members[server]!.last, ('id-bob', 'ADMIN'));
    expect(tester.widget<Text>(find.byKey(const Key('role-id-bob'))).data, 'Admin');

    await memberAction(tester, 'id-bob', 'Remove from server');
    expect(find.text('Remove bob?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pumpAndSettle();

    expect(memberCount(tester), '1');
    expect(backend.members[server]!.map((m) => m.$1), ['id-alice']);
  });

  testWidgets('the owner hands the server over and becomes an admin', (tester) async {
    final server = seedServer([('id-bob', 'MEMBER')]);
    await pumpApp(tester, email: 'alice@example.com');
    await openServer(tester);

    await memberAction(tester, 'id-bob', 'Transfer ownership');
    await tester.tap(find.widgetWithText(FilledButton, 'Transfer ownership'));
    await tester.pumpAndSettle();

    expect(backend.servers[server]!['ownerId'], 'id-bob');
    expect(tester.widget<Text>(find.byKey(const Key('role-id-bob'))).data, 'Owner');
    expect(tester.widget<Text>(find.byKey(const Key('role-id-alice'))).data, 'Admin');
    // No longer the owner: leave instead of delete.
    await tester.tap(find.byTooltip('Server menu'));
    await tester.pumpAndSettle();
    expect(find.text('Leave server'), findsOneWidget);
    expect(find.text('Delete server'), findsNothing);
  });

  testWidgets('an admin manages the server and removes members, but not roles or the owner', (tester) async {
    seedServer([('id-bob', 'ADMIN'), ('id-carol', 'MEMBER')]);
    await pumpApp(tester, email: 'bob@example.com');
    await openServer(tester);

    expect(find.byKey(const Key('member-menu-id-alice')), findsNothing);
    expect(find.byKey(const Key('member-menu-id-bob')), findsNothing);
    await tester.tap(find.byKey(const Key('member-menu-id-carol')));
    await tester.pumpAndSettle();
    expect(find.text('Remove from server'), findsOneWidget);
    expect(find.text('Make admin'), findsNothing);
    expect(find.text('Transfer ownership'), findsNothing);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Server menu'));
    await tester.pumpAndSettle();
    expect(find.text('Rename server'), findsOneWidget);
    expect(find.text('Leave server'), findsOneWidget);
    expect(find.text('Delete server'), findsNothing);
  });

  testWidgets('someone removed is sent home and told', (tester) async {
    final server = seedServer([('id-bob', 'MEMBER')]);
    await pumpApp(tester, email: 'bob@example.com');
    await openServer(tester);
    expect(find.text('#general'), findsOneWidget);

    backend.members[server]!.removeWhere((m) => m.$1 == 'id-bob');
    backend.realtime.emit('/topic/users/id-bob', 'server.removed', {'serverId': server});
    await tester.pumpAndSettle();

    expect(find.text('You were removed from Club.'), findsOneWidget);
    expect(find.byTooltip('Club'), findsNothing);
    expect(find.text('#general'), findsNothing);
  });

  testWidgets('the members dialog works where the member column does not fit', (tester) async {
    seedServer([('id-bob', 'MEMBER')]);
    await pumpApp(tester, email: 'alice@example.com');
    tester.view.physicalSize = const Size(900, 800);
    await openServer(tester);
    expect(find.byKey(const Key('member-count')), findsNothing);

    await tester.tap(find.byTooltip('Server menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Members'));
    await tester.pumpAndSettle();
    expect(memberCount(tester), '2');
    expect(find.byKey(const Key('member-menu-id-bob')), findsOneWidget);
  });

  testWidgets('account: see devices, sign out the others, change the password', (tester) async {
    backend.sessionFor('alice@example.com', device: 'Phone');
    await pumpApp(tester, email: 'alice@example.com');

    await tester.tap(find.byTooltip('Account'));
    await tester.pumpAndSettle();
    expect(find.text('Laptop'), findsOneWidget);
    expect(find.text('This device'), findsOneWidget);
    expect(find.text('Phone'), findsOneWidget);

    await tester.tap(find.text('Sign out all other devices'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out 1'));
    await tester.pumpAndSettle();
    expect(find.text('Phone'), findsNothing);
    expect(backend.sessions.values.map((s) => s.device), ['Laptop']);

    await tester.enterText(find.byKey(const Key('current-password')), 'wrong');
    await tester.enterText(find.byKey(const Key('new-password')), 'NewPassword456');
    await tester.enterText(find.byKey(const Key('confirm-new-password')), 'NewPassword456');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Change password'));
    await tester.tap(find.widgetWithText(FilledButton, 'Change password'));
    await tester.pumpAndSettle();
    expect(find.text('Current password is incorrect.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('current-password')), 'Password123');
    await tester.tap(find.widgetWithText(FilledButton, 'Change password'));
    await tester.pumpAndSettle();
    expect(find.text('Password changed.'), findsOneWidget);
    expect(backend.users['alice@example.com']!['password'], 'NewPassword456');
  });

  testWidgets('forgot password: code by email, new password, back to log in', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();
    expect(find.text('Reset your password'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('reset-email')), 'alice@example.com');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reset-sent')), findsOneWidget);
    final code = backend.resetCodes['alice@example.com']!;

    await tester.enterText(find.byKey(const Key('reset-code')), 'WRONG-CODE');
    await tester.enterText(find.byKey(const Key('reset-password')), 'NewPassword456');
    await tester.enterText(find.byKey(const Key('reset-confirm')), 'NewPassword456');
    await tester.tap(find.text('Set new password'));
    await tester.pumpAndSettle();
    expect(find.text('Code is wrong or has expired.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('reset-code')), code.toLowerCase());
    await tester.tap(find.text('Set new password'));
    await tester.pumpAndSettle();

    expect(find.text('Log in to doriuss'), findsOneWidget);
    expect(find.text('Password changed. Log in with your new password.'), findsOneWidget);
    expect(backend.users['alice@example.com']!['password'], 'NewPassword456');
  });
}
