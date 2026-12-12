import 'dart:io';

/// How this device appears in the user's device list, e.g. "Linux · desk".
String deviceName() {
  final os = switch (Platform.operatingSystem) {
    'linux' => 'Linux',
    'windows' => 'Windows',
    'macos' => 'macOS',
    'android' => 'Android',
    'ios' => 'iOS',
    final other => other,
  };
  try {
    final host = Platform.localHostname.trim();
    return host.isEmpty ? os : '$os · $host';
  } on Object {
    return os;
  }
}
