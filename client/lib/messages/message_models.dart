// JSON shapes for /api/v1/channels/{id}/messages and /api/v1/messages/{id},
// plus the client-only state of a message still being sent.

class MessageAuthor {
  const MessageAuthor({required this.id, required this.username, required this.displayName});

  final String id;
  final String username;
  final String displayName;

  static MessageAuthor fromJson(Map<String, Object?> json) => MessageAuthor(
        id: json['id'] as String,
        username: json['username'] as String,
        displayName: json['displayName'] as String,
      );
}

enum SendState {
  /// Saved on the server; [ChatMessage.id] is the server's id.
  sent,

  /// Shown straight away while the request is in flight; [ChatMessage.id] is local.
  sending,

  /// The request failed; the user can retry or discard it.
  failed,
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.channelId,
    required this.author,
    required this.content,
    required this.createdAt,
    this.editedAt,
    this.sendState = SendState.sent,
  });

  final String id;
  final String channelId;
  final MessageAuthor author;
  final String content;
  final DateTime createdAt;
  final DateTime? editedAt;
  final SendState sendState;

  bool get isSent => sendState == SendState.sent;

  static ChatMessage fromJson(Map<String, Object?> json) => ChatMessage(
        id: json['id'] as String,
        channelId: json['channelId'] as String,
        author: MessageAuthor.fromJson(json['author'] as Map<String, Object?>),
        content: json['content'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
        editedAt: json['editedAt'] == null ? null : DateTime.parse(json['editedAt'] as String),
      );

  ChatMessage withSendState(SendState sendState) => ChatMessage(
        id: id,
        channelId: channelId,
        author: author,
        content: content,
        createdAt: createdAt,
        editedAt: editedAt,
        sendState: sendState,
      );

  @override
  String toString() => 'ChatMessage{id: $id, content: $content, $sendState}';
}

/// One channel's loaded history, oldest first. Unsent messages are always last.
class MessagesState {
  const MessagesState({required this.messages, required this.hasOlder, this.loadingOlder = false});

  final List<ChatMessage> messages;

  /// False once the start of the channel has been loaded.
  final bool hasOlder;
  final bool loadingOlder;

  MessagesState copyWith({List<ChatMessage>? messages, bool? hasOlder, bool? loadingOlder}) => MessagesState(
        messages: messages ?? this.messages,
        hasOlder: hasOlder ?? this.hasOlder,
        loadingOlder: loadingOlder ?? this.loadingOlder,
      );
}
