import 'package:client/auth/auth_notifier.dart';
import 'package:client/core/token_storage.dart';
import 'package:client/main.dart';
import 'package:client/realtime/realtime.dart';
import 'package:client/voice/voice_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_backend.dart';
import 'test_app.dart';

void main() {
  late FakeBackend backend;
  late String serverId;
  late String voice;

  /// Alice owns "Club", which Bob has joined, and is looking at its General voice channel.
  Future<void> openVoiceChannel(WidgetTester tester) async {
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
    voice = backend.channels[serverId]!.firstWhere((c) => c['type'] == 'VOICE')['id'] as String;
    backend.members[serverId]!.add(('id-bob', 'MEMBER'));
    backend.realtime.emit(Topics.server(serverId), 'members.changed', {'serverId': serverId});
    await tester.tap(find.byKey(Key('channel-$voice')));
    await tester.pumpAndSettle();
  }

  Future<FakeVoiceEngine> joinCall(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('voice-join')));
    await tester.pumpAndSettle();
    return backend.voiceEngines.last;
  }

  setUp(() {
    backend = FakeBackend()
      ..addUser('alice', 'alice@example.com', 'Password123')
      ..addUser('bob', 'bob@example.com', 'Password123');
  });

  testWidgets('join a call, see who speaks, mute, and leave', (tester) async {
    await openVoiceChannel(tester);
    expect(find.text('No one is here yet'), findsOneWidget);
    expect(find.byKey(const Key('voice-bar')), findsNothing);

    final engine = await joinCall(tester);
    expect(engine.url, 'ws://voice.test');
    expect(engine.micEnabled, isTrue);
    expect(find.byKey(const Key('voice-tile-id-alice')), findsOneWidget);
    expect(find.byKey(const Key('voice-bar')), findsOneWidget);
    expect(find.text('Voice connected'), findsOneWidget);

    engine.addRemote('id-bob');
    await tester.pump();
    expect(find.byKey(const Key('voice-tile-id-bob')), findsOneWidget);
    engine.setSpeaking({'id-bob'});
    await tester.pump();
    expect(find.byKey(const Key('speaking-id-bob')), findsOneWidget);

    await tester.tap(find.byKey(const Key('voice-mute')));
    await tester.pumpAndSettle();
    expect(engine.micEnabled, isFalse);
    expect(find.byKey(const Key('muted-id-alice')), findsOneWidget);

    engine.setStatus(VoiceStatus.reconnecting);
    await tester.pump();
    expect(find.byKey(const Key('voice-status')), findsOneWidget);
    engine.setStatus(VoiceStatus.connected);
    await tester.pump();

    await tester.tap(find.byKey(const Key('voice-leave')));
    await tester.pumpAndSettle();
    expect(engine.disconnected, isTrue);
    expect(find.byKey(const Key('voice-bar')), findsNothing);
    expect(find.byKey(const Key('voice-join')), findsOneWidget);
  });

  testWidgets('who is in voice shows in the sidebar and lobby, and follows voice.changed', (tester) async {
    await openVoiceChannel(tester);
    expect(find.byKey(Key('voice-roster-$voice-id-bob')), findsNothing);

    backend.realtime.emit(Topics.server(serverId), 'voice.changed', {
      'serverId': serverId,
      'channelId': voice,
      'participants': ['id-bob'],
    });
    await tester.pump();
    expect(find.byKey(Key('voice-roster-$voice-id-bob')), findsOneWidget);
    expect(find.text('bob is here'), findsOneWidget);

    backend.realtime.emit(Topics.server(serverId), 'voice.changed', {
      'serverId': serverId,
      'channelId': voice,
      'participants': <String>[],
    });
    await tester.pump();
    expect(find.byKey(Key('voice-roster-$voice-id-bob')), findsNothing);
    expect(find.text('No one is here yet'), findsOneWidget);
  });

  testWidgets('a refused join says why and leaves no call behind', (tester) async {
    backend.voiceDisabled = true;
    await openVoiceChannel(tester);

    await tester.tap(find.byKey(const Key('voice-join')));
    await tester.pumpAndSettle();
    expect(find.textContaining("Couldn't join voice"), findsOneWidget);
    expect(find.byKey(const Key('voice-bar')), findsNothing);
    expect(backend.voiceEngines.single.disconnected, isTrue);
  });

  testWidgets('a call the server ends says why', (tester) async {
    await openVoiceChannel(tester);
    final engine = await joinCall(tester);

    engine.end('You joined this call from another device');
    await tester.pumpAndSettle();
    expect(find.text('You joined this call from another device'), findsOneWidget);
    expect(find.byKey(const Key('voice-bar')), findsNothing);
    expect(engine.disconnected, isTrue);
  });

  testWidgets("someone else's volume is set just for you", (tester) async {
    await openVoiceChannel(tester);
    final engine = await joinCall(tester);
    engine.addRemote('id-bob');
    await tester.pump();

    await tester.tap(find.byKey(const Key('voice-tile-id-bob')));
    await tester.pumpAndSettle();
    await tester.drag(find.byKey(const Key('volume-slider')), const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(engine.volumes['id-bob'], 0);

    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(engine.volumes['id-bob'], 1);
  });

  testWidgets('deleting the server ends its call', (tester) async {
    await openVoiceChannel(tester);
    final engine = await joinCall(tester);

    await tester.tap(find.byTooltip('Server menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete server'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete server'));
    await tester.pumpAndSettle();

    expect(engine.disconnected, isTrue);
    expect(find.byKey(const Key('voice-bar')), findsNothing);
  });

  testWidgets('calls are end-to-end encrypted, and a replaced key reaches the engine', (tester) async {
    await openVoiceChannel(tester);
    final engine = await joinCall(tester);
    expect(engine.keys.single.index, 0);
    expect(engine.keys.single.key, backend.voiceKey(serverId)['key']);
    expect(find.byKey(const Key('voice-e2ee')), findsOneWidget);

    backend.rotateVoiceKey(serverId);
    await tester.pumpAndSettle();
    expect(engine.keys.last.index, 1);
    expect(engine.keys.last.key, backend.voiceKey(serverId)['key']);

    engine.addRemote('id-bob');
    engine.setUndecryptable('id-bob', true);
    await tester.pump();
    expect(find.byKey(const Key('undecryptable-id-bob')), findsOneWidget);
    engine.setUndecryptable('id-bob', false);
    await tester.pump();
    expect(find.byKey(const Key('undecryptable-id-bob')), findsNothing);
  });

  testWidgets('a backend that sends no call key gets no call', (tester) async {
    backend.voiceKeyMissing = true;
    await openVoiceChannel(tester);
    await tester.tap(find.byKey(const Key('voice-join')));
    await tester.pumpAndSettle();
    expect(find.textContaining("Couldn't join voice."), findsOneWidget);
    expect(backend.voiceEngines.single.keys, isEmpty);
    expect(find.byKey(const Key('voice-join')), findsOneWidget);
  });

  testWidgets('camera and screen share show as tiles, and a shared screen takes the spotlight', (tester) async {
    await openVoiceChannel(tester);
    final engine = await joinCall(tester);

    await tester.tap(find.byKey(const Key('voice-camera')));
    await tester.pumpAndSettle();
    expect(engine.cameraOn, isTrue);
    expect(find.byKey(const Key('video-cam-id-alice')), findsOneWidget);

    // Cancelling the picker shares nothing.
    engine.cancelShare = true;
    await tester.tap(find.byKey(const Key('voice-share')));
    await tester.pumpAndSettle();
    expect(engine.sharing, isFalse);
    expect(find.byKey(const Key('voice-screen-id-alice')), findsNothing);

    // Our own screen is a tile, not the spotlight.
    engine.cancelShare = false;
    await tester.tap(find.byKey(const Key('voice-share')));
    await tester.pumpAndSettle();
    expect(engine.sharing, isTrue);
    expect(engine.sharedAudio, isTrue);
    expect(find.byKey(const Key('voice-screen-id-alice')), findsOneWidget);
    expect(find.byKey(const Key('voice-spotlight')), findsNothing);

    // Bob's screen is.
    engine.addRemote('id-bob', screen: true);
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(const Key('voice-spotlight')),
        matching: find.byKey(const Key('video-screen-id-bob')),
      ),
      findsOneWidget,
    );

    // Choose ours instead, then everyone, then stop sharing.
    await tester.tap(find.byKey(const Key('voice-screen-id-alice')));
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(const Key('voice-spotlight')),
        matching: find.byKey(const Key('video-screen-id-alice')),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('voice-show-all')));
    await tester.pump();
    expect(find.byKey(const Key('voice-spotlight')), findsNothing);
    expect(find.byKey(const Key('voice-screen-id-bob')), findsOneWidget);

    await tester.tap(find.byKey(const Key('voice-share')));
    await tester.pumpAndSettle();
    expect(engine.sharing, isFalse);
    expect(find.byKey(const Key('voice-screen-id-alice')), findsNothing);
  });

  testWidgets("a camera that won't start says so and stays off", (tester) async {
    await openVoiceChannel(tester);
    final engine = await joinCall(tester);
    engine.failCamera = Exception('no camera');
    await tester.tap(find.byKey(const Key('voice-camera')));
    await tester.pumpAndSettle();
    expect(find.textContaining("Couldn't turn on your camera."), findsOneWidget);
    expect(find.byTooltip('Turn camera on'), findsOneWidget);
  });

  testWidgets('where computer audio would echo the call, sharing asks first', (tester) async {
    await openVoiceChannel(tester);
    final engine = await joinCall(tester);
    engine.shareAudioEchoesCall = true;

    await tester.tap(find.byKey(const Key('voice-share')));
    await tester.pumpAndSettle();
    expect(find.text('Share computer audio?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('share-screen-only')));
    await tester.pumpAndSettle();
    expect(engine.sharing, isTrue);
    expect(engine.sharedAudio, isFalse);

    // Stopping doesn't ask.
    await tester.tap(find.byKey(const Key('voice-share')));
    await tester.pumpAndSettle();
    expect(find.text('Share computer audio?'), findsNothing);
    expect(engine.sharing, isFalse);
  });
}
