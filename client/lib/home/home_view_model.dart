import 'package:flutter/foundation.dart';

import '../core/api_exceptions.dart';
import '../ping.dart';
import 'ping_repository.dart';

class HomeViewModel extends ChangeNotifier {
  HomeViewModel(this._pings);

  final PingRepository _pings;

  Ping? ping;
  String? error;
  bool isLoading = false;

  Future<void> pingApi() async {
    isLoading = true;
    notifyListeners();
    try {
      ping = await _pings.ping();
      error = null;
    } on AppException catch (e) {
      // A 401 here also triggers ApiClient.unauthorized -> back to login.
      ping = null;
      error = e.message;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }
}
