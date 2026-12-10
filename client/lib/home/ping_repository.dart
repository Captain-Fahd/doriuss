import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import '../core/providers.dart';
import '../ping.dart';

final pingRepositoryProvider = Provider<PingRepository>((ref) => PingRepository(ref.watch(apiClientProvider)));

/// Pinged each time the home pane opens; `ref.invalidate(pingProvider)` pings again.
final pingProvider = FutureProvider.autoDispose<Ping>((ref) => ref.watch(pingRepositoryProvider).ping());

class PingRepository {
  PingRepository(this._api);

  final ApiClient _api;

  /// Authenticated health check: also proves the stored token works.
  Future<Ping> ping() async => Ping.fromJson(await _api.get('/api/v1/ping'));
}
