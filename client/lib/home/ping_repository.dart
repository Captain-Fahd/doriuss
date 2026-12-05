import '../core/api_client.dart';
import '../ping.dart';

class PingRepository {
  PingRepository(this._api);

  final ApiClient _api;

  /// Authenticated health check: also proves the stored token works.
  Future<Ping> ping() async => Ping.fromJson(await _api.get('/api/v1/ping'));
}
