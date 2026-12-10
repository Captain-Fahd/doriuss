import 'package:client/core/api_client.dart';
import 'package:client/core/providers.dart';
import 'package:client/core/token_storage.dart';
import 'package:client/realtime/realtime_providers.dart';
import 'package:client/voice/voice_notifier.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_backend.dart';
import 'fake_realtime.dart';

/// A container wired to [backend] instead of the network and secure storage, and to
/// [realtime] (by default [FakeBackend.realtime]) instead of a WebSocket.
/// Calls use [FakeBackend.newVoiceEngine] instead of WebRTC. Disposed automatically at the end of the test.
ProviderContainer testContainer(FakeBackend backend, TokenStorage storage, {FakeRealtime? realtime}) {
  final live = realtime ?? backend.realtime;
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      tokenStorageProvider.overrideWithValue(storage),
      realtimeProvider.overrideWithValue(live),
      voiceEngineFactoryProvider.overrideWithValue(backend.newVoiceEngine),
      apiClientProvider.overrideWith((ref) {
        final client = ApiClient(tokenStorage: storage, httpClient: backend.client, baseUrl: 'http://test');
        ref.onDispose(client.dispose);
        return client;
      }),
    ],
  );
  addTearDown(container.dispose);
  return container;
}
