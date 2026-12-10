import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_notifier.dart';
import '../core/api_exceptions.dart';
import '../realtime/realtime.dart';
import '../realtime/realtime_providers.dart';
import 'message_models.dart';
import 'message_repository.dart';

/// A text channel's messages, keyed by channel id: a page of history, kept live by the
/// channel's topic, with older pages loaded on demand.
///
/// Sending is optimistic: the message shows at once as [SendState.sending] and is swapped
/// for the server's copy when the request returns (or the live event arrives, if sooner).
final messagesProvider =
    AsyncNotifierProvider.autoDispose.family<MessagesNotifier, MessagesState, String>(MessagesNotifier.new);

class MessagesNotifier extends AsyncNotifier<MessagesState> {
  MessagesNotifier(this.channelId);

  final String channelId;

  static const pageSize = 50;

  MessageRepository get _repo => ref.read(messageRepositoryProvider);
  final _early = <RealtimeEvent>[];
  var _localIds = 0;

  @override
  Future<MessagesState> build() async {
    final realtime = ref.watch(realtimeProvider);
    final events = realtime.events(Topics.channel(channelId)).listen(_onEvent);
    // Anything sent while we were disconnected (or before the subscription was live) is fetched again.
    final connects = realtime.statusChanges.where((s) => s == RealtimeStatus.connected).listen((_) => _catchUp());
    ref.onDispose(() {
      events.cancel();
      connects.cancel();
    });

    final page = await ref.watch(messageRepositoryProvider).history(channelId, limit: pageSize);
    var loaded = MessagesState(messages: page, hasOlder: page.length == pageSize);
    for (final event in _early) {
      loaded = _apply(loaded, event);
    }
    _early.clear();
    return loaded;
  }

  /// Shows [content] at once and sends it. Failures stay in the list as [SendState.failed].
  Future<void> send(String content) async {
    final text = content.trim();
    final me = ref.read(currentUserProvider);
    if (text.isEmpty || me == null) return;
    final local = ChatMessage(
      id: 'local-${_localIds++}',
      channelId: channelId,
      author: MessageAuthor(id: me.id, username: me.username, displayName: me.displayName),
      content: text,
      createdAt: DateTime.now(),
      sendState: SendState.sending,
    );
    _update((s) => s.copyWith(messages: [...s.messages, local]));
    await _deliver(local);
  }

  Future<void> retry(String localId) async {
    final message = _find(localId);
    if (message == null || message.sendState != SendState.failed) return;
    _replace(localId, message.withSendState(SendState.sending));
    await _deliver(message);
  }

  void discard(String localId) => _update((s) => s.copyWith(messages: _without(s.messages, localId)));

  /// Throws [AppException] for the caller to show.
  Future<void> edit(String messageId, String content) async {
    final saved = await _repo.edit(messageId, content.trim());
    _update((s) => _upsert(s, saved));
  }

  /// Throws [AppException] for the caller to show.
  Future<void> delete(String messageId) async {
    await _repo.delete(messageId);
    _update((s) => s.copyWith(messages: _without(s.messages, messageId)));
  }

  /// Loads the page before the oldest loaded message. Safe to call repeatedly while scrolling.
  Future<void> loadOlder() async {
    final current = state.value;
    if (current == null || !current.hasOlder || current.loadingOlder) return;
    final oldest = current.messages.where((m) => m.isSent).firstOrNull;
    if (oldest == null) return;
    state = AsyncData(current.copyWith(loadingOlder: true));
    try {
      final page = await _repo.history(channelId, before: oldest.id, limit: pageSize);
      _update((s) {
        final known = s.messages.map((m) => m.id).toSet();
        return s.copyWith(
          messages: [...page.where((m) => !known.contains(m.id)), ...s.messages],
          hasOlder: page.length == pageSize,
          loadingOlder: false,
        );
      });
    } on AppException {
      _update((s) => s.copyWith(loadingOlder: false));
    }
  }

  Future<void> _deliver(ChatMessage local) async {
    try {
      final saved = await _repo.send(channelId, local.content);
      _update((s) => _upsert(s.copyWith(messages: _without(s.messages, local.id)), saved));
    } on AppException {
      _replace(local.id, local.withSendState(SendState.failed));
    }
  }

  /// Refetches the newest page and merges it in: within that page the server's copy wins
  /// (so edits and deletes made while away show up); older loaded pages are kept.
  Future<void> _catchUp() async {
    if (state.value == null) return;
    final List<ChatMessage> page;
    try {
      page = await _repo.history(channelId, limit: pageSize);
    } on AppException {
      return;
    }
    _update((s) {
      final unsent = s.messages.where((m) => !m.isSent);
      if (page.length < pageSize) {
        return s.copyWith(messages: [...page, ...unsent], hasOlder: false);
      }
      final cutoff = page.first.createdAt;
      final older = s.messages.where((m) => m.isSent && m.createdAt.isBefore(cutoff));
      return s.copyWith(messages: [...older, ...page, ...unsent]);
    });
  }

  void _onEvent(RealtimeEvent event) {
    final current = state.value;
    if (current == null) {
      _early.add(event);
      return;
    }
    state = AsyncData(_apply(current, event));
  }

  MessagesState _apply(MessagesState s, RealtimeEvent event) {
    switch (event.type) {
      case 'message.created':
        final message = ChatMessage.fromJson(event.data);
        // Our own message's event can beat the POST response; drop the matching placeholder.
        final placeholder = s.messages
            .where((m) => m.sendState == SendState.sending && m.author.id == message.author.id && m.content == message.content)
            .firstOrNull;
        final messages = placeholder == null ? s.messages : _without(s.messages, placeholder.id);
        return _upsert(s.copyWith(messages: messages), message);
      case 'message.updated':
        return _upsert(s, ChatMessage.fromJson(event.data));
      case 'message.deleted':
        final id = event.data['id'];
        return id is String ? s.copyWith(messages: _without(s.messages, id)) : s;
    }
    return s;
  }

  /// Replaces the message with the same id, or inserts it in time order before unsent ones.
  static MessagesState _upsert(MessagesState s, ChatMessage message) {
    final index = s.messages.indexWhere((m) => m.id == message.id);
    if (index >= 0) {
      return s.copyWith(messages: [...s.messages]..[index] = message);
    }
    final messages = [...s.messages];
    var at = messages.length;
    while (at > 0 &&
        (!messages[at - 1].isSent || messages[at - 1].createdAt.isAfter(message.createdAt))) {
      at--;
    }
    messages.insert(at, message);
    return s.copyWith(messages: messages);
  }

  static List<ChatMessage> _without(List<ChatMessage> messages, String id) =>
      messages.where((m) => m.id != id).toList();

  ChatMessage? _find(String id) => state.value?.messages.where((m) => m.id == id).firstOrNull;

  void _replace(String id, ChatMessage message) =>
      _update((s) => s.copyWith(messages: [for (final m in s.messages) m.id == id ? message : m]));

  void _update(MessagesState Function(MessagesState) change) {
    final current = state.value;
    if (current != null) state = AsyncData(change(current));
  }
}
