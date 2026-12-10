import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_notifier.dart';
import '../realtime/realtime.dart';
import '../realtime/realtime_providers.dart';

class TypingUser {
  const TypingUser({required this.userId, required this.displayName});

  final String userId;
  final String displayName;
}

/// Who else is typing in a channel. Each typing event shows the person for [visibleFor];
/// a message from them ends it sooner.
final typingProvider =
    NotifierProvider.autoDispose.family<TypingNotifier, List<TypingUser>, String>(TypingNotifier.new);

class TypingNotifier extends Notifier<List<TypingUser>> {
  TypingNotifier(this.channelId);

  final String channelId;

  /// The server lets one typing event through per user every 3s; a little longer than
  /// twice that covers one lost event.
  static const visibleFor = Duration(seconds: 7);

  /// How often the composer may send its own typing event.
  static const sendEvery = Duration(seconds: 3);

  final _timers = <String, Timer>{};

  @override
  List<TypingUser> build() {
    final sub = ref.watch(realtimeProvider).events(Topics.channel(channelId)).listen(_onEvent);
    ref.onDispose(() {
      sub.cancel();
      for (final timer in _timers.values) {
        timer.cancel();
      }
      _timers.clear();
    });
    return const [];
  }

  void _onEvent(RealtimeEvent event) {
    switch (event.type) {
      case 'typing':
        final userId = event.data['userId'];
        if (userId is! String || userId == ref.read(currentUserProvider)?.id) return;
        final name = event.data['displayName'] as String? ?? event.data['username'] as String? ?? 'Someone';
        _timers[userId]?.cancel();
        _timers[userId] = Timer(visibleFor, () => _remove(userId));
        state = [...state.where((t) => t.userId != userId), TypingUser(userId: userId, displayName: name)];
      case 'message.created':
        final author = event.data['author'];
        if (author is Map && author['id'] is String) _remove(author['id'] as String);
    }
  }

  void _remove(String userId) {
    _timers.remove(userId)?.cancel();
    if (state.any((t) => t.userId == userId)) state = state.where((t) => t.userId != userId).toList();
  }
}

/// "Ana is typing", "Ana and Ben are typing", "Several people are typing"; null when nobody is.
String? describeTyping(List<TypingUser> users) => switch (users) {
      [] => null,
      [final a] => '${a.displayName} is typing',
      [final a, final b] => '${a.displayName} and ${b.displayName} are typing',
      [final a, final b, final c] => '${a.displayName}, ${b.displayName} and ${c.displayName} are typing',
      _ => 'Several people are typing',
    };
