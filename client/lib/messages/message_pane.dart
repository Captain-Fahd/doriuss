import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../auth/auth_notifier.dart';
import '../channels/channel_models.dart';
import '../channels/channel_view.dart';
import '../core/brand.dart';
import '../core/error_text.dart';
import '../core/theme.dart';
import '../realtime/realtime.dart';
import '../realtime/realtime_providers.dart';
import '../servers/servers_notifier.dart';
import '../shell/dialogs.dart';
import 'message_models.dart';
import 'messages_notifier.dart';
import 'time_format.dart';
import 'typing_notifier.dart';

/// A text channel's history, newest at the bottom, with the composer under it.
class MessagePane extends ConsumerStatefulWidget {
  const MessagePane({super.key, required this.channel});

  final Channel channel;

  @override
  ConsumerState<MessagePane> createState() => _MessagePaneState();
}

class _MessagePaneState extends ConsumerState<MessagePane> {
  final _scroll = ScrollController();

  /// Messages by the same person this close together share one header.
  static const _groupWindow = Duration(minutes: 7);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadOlder);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// The list is reversed, so "older" is towards maxScrollExtent.
  void _maybeLoadOlder() {
    if (_scroll.hasClients && _scroll.position.extentAfter < 400) {
      ref.read(messagesProvider(widget.channel.id).notifier).loadOlder();
    }
  }

  @override
  Widget build(BuildContext context) {
    final channel = widget.channel;
    final messages = ref.watch(messagesProvider(channel.id));
    final p = Palette.of(context);

    final Widget history = switch (messages) {
      AsyncData(:final value) => _history(value),
      AsyncError(:final error) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(describeError(error), style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => ref.invalidate(messagesProvider(channel.id)),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
      _ => const Center(child: SizedBox.square(dimension: 16, child: CircularProgressIndicator())),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: history),
        if (ref.watch(realtimeStatusProvider) == RealtimeStatus.reconnecting)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Row(
              key: const Key('reconnecting'),
              children: [
                StatusDot(color: p.negative),
                const SizedBox(width: 8),
                Text('Live updates paused, reconnecting', style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        Composer(channel: channel),
        _TypingLine(channelId: channel.id),
      ],
    );
  }

  Widget _history(MessagesState state) {
    final list = state.messages;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _maybeLoadOlder(); // fill a tall window that doesn't scroll yet
    });
    return ListView.builder(
      key: const Key('message-list'),
      controller: _scroll,
      reverse: true,
      padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
      itemCount: list.length + 1,
      itemBuilder: (context, index) {
        if (index == list.length) {
          return state.hasOlder
              ? const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: SizedBox.square(dimension: 16, child: CircularProgressIndicator())),
                )
              : ChannelIntro(channel: widget.channel, hasMessages: list.isNotEmpty);
        }
        final i = list.length - 1 - index;
        final message = list[i];
        final previous = i > 0 ? list[i - 1] : null;
        final newDay = previous == null || !isSameDay(previous.createdAt, message.createdAt);
        final grouped = !newDay &&
            previous.author.id == message.author.id &&
            message.createdAt.difference(previous.createdAt) < _groupWindow;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (newDay) _DayDivider(day: message.createdAt),
            MessageTile(key: ValueKey(message.id), message: message, channel: widget.channel, grouped: grouped),
          ],
        );
      },
    );
  }
}

class _DayDivider extends StatelessWidget {
  const _DayDivider({required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    // Centred and unruled, as in Messages.
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 4),
      child: Text(
        formatDay(day),
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: p.muted, fontFeatures: kTabular),
      ),
    );
  }
}

/// One message. Hovering shows the time (in a group) and the edit/delete actions allowed.
class MessageTile extends ConsumerStatefulWidget {
  const MessageTile({super.key, required this.message, required this.channel, required this.grouped});

  final ChatMessage message;
  final Channel channel;

  /// Same author as the message above, shortly after: no avatar or name.
  final bool grouped;

  @override
  ConsumerState<MessageTile> createState() => _MessageTileState();
}

class _MessageTileState extends ConsumerState<MessageTile> {
  static const _gutter = 64.0;

  var _hover = false;
  TextEditingController? _editing;

  MessagesNotifier get _notifier => ref.read(messagesProvider(widget.channel.id).notifier);

  @override
  void dispose() {
    _editing?.dispose();
    super.dispose();
  }

  void _startEdit() => setState(() => _editing = TextEditingController(text: widget.message.content));

  void _cancelEdit() {
    _editing?.dispose();
    setState(() => _editing = null);
  }

  Future<void> _saveEdit() async {
    final text = _editing?.text.trim() ?? '';
    if (text.isEmpty || text == widget.message.content) return _cancelEdit();
    try {
      await _notifier.edit(widget.message.id, text);
      if (mounted) _cancelEdit();
    } on Exception catch (e) {
      _snack(describeError(e));
    }
  }

  Future<void> _delete() async {
    final ok = await confirm(
      context,
      title: 'Delete message?',
      message: 'It will be removed for everyone. This cannot be undone.',
      action: 'Delete message',
    );
    if (!ok) return;
    try {
      await _notifier.delete(widget.message.id);
    } on Exception catch (e) {
      _snack(describeError(e));
    }
  }

  void _snack(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final p = Palette.of(context);
    final theme = Theme.of(context);
    final mine = message.author.id == ref.watch(currentUserProvider)?.id;
    final manager = ref.watch(canManageServerProvider(widget.channel.serverId));
    final canEdit = mine && message.isSent;
    final canDelete = message.isSent && (mine || manager);

    final body = _editing != null
        ? _EditField(controller: _editing!, onSave: _saveEdit, onCancel: _cancelEdit)
        : Text.rich(
            TextSpan(
              text: message.content,
              children: [
                if (message.editedAt != null)
                  TextSpan(text: '  (edited)', style: TextStyle(fontSize: 12, color: p.muted)),
              ],
            ),
            key: Key('message-${message.id}'),
            style: TextStyle(
              fontSize: 15,
              height: 1.45,
              color: message.isSent ? p.text : p.muted,
            ),
          );

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!widget.grouped)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(
                  child: Text(
                    message.author.displayName,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(color: p.text),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  formatTime(message.createdAt),
                  style: TextStyle(fontSize: 12, color: p.muted, fontFeatures: kTabular),
                ),
              ],
            ),
          ),
        body,
        if (message.sendState == SendState.failed)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                Icon(LucideIcons.circleAlert, size: 14, color: p.negative),
                const SizedBox(width: 6),
                Text('Not sent', style: TextStyle(fontSize: 12, color: p.negative)),
                const SizedBox(width: 12),
                _InlineAction(label: 'Retry', onTap: () => _notifier.retry(message.id)),
                const SizedBox(width: 12),
                _InlineAction(label: 'Discard', onTap: () => _notifier.discard(message.id)),
              ],
            ),
          ),
      ],
    );

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: kFast,
        color: _hover || _editing != null ? p.text.withValues(alpha: 0.03) : Colors.transparent,
        padding: EdgeInsets.fromLTRB(0, widget.grouped ? 2 : 12, 24, 2),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: _gutter,
                  child: widget.grouped
                      ? Padding(
                          padding: const EdgeInsets.only(top: 1, right: 12),
                          child: Text(
                            _hover ? formatTime(message.createdAt) : '',
                            textAlign: TextAlign.right,
                            style: TextStyle(fontSize: 11, height: 20 / 11, color: p.muted, fontFeatures: kTabular),
                          ),
                        )
                      : Padding(
                          padding: const EdgeInsets.only(left: 24, right: 8, top: 2),
                          child: Align(
                            alignment: Alignment.topLeft,
                            child: Avatar(
                              seed: message.author.id,
                              label: initialOf(message.author.displayName),
                              size: 32,
                            ),
                          ),
                        ),
                ),
                Expanded(child: content),
              ],
            ),
            if (_hover && _editing == null && (canEdit || canDelete))
              Positioned(
                top: widget.grouped ? -6 : -4,
                right: 0,
                child: _HoverActions(
                  onEdit: canEdit ? _startEdit : null,
                  onDelete: canDelete ? _delete : null,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HoverActions extends StatelessWidget {
  const _HoverActions({this.onEdit, this.onDelete});

  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    Widget button(IconData icon, String tooltip, VoidCallback onTap, Color color) => IconButton(
          tooltip: tooltip,
          onPressed: onTap,
          visualDensity: VisualDensity.compact,
          iconSize: 16,
          icon: Icon(icon, color: color),
        );
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: p.card,
        shape: continuous(kRadiusControl, BorderSide(color: p.hairline)),
        shadows: [BoxShadow(color: p.shadow.withValues(alpha: 0.5), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onEdit != null) button(LucideIcons.pencil, 'Edit message', onEdit!, p.secondary),
          if (onDelete != null) button(LucideIcons.trash2, 'Delete message', onDelete!, p.negative),
        ],
      ),
    );
  }
}

class _InlineAction extends StatelessWidget {
  const _InlineAction({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(kRadiusRow),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          child: Text(
            label,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Palette.of(context).accentInk),
          ),
        ),
      );
}

/// Enter saves, Shift+Enter is a new line, Escape cancels.
class _EditField extends StatelessWidget {
  const _EditField({required this.controller, required this.onSave, required this.onCancel});

  final TextEditingController controller;
  final VoidCallback onSave;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Focus(
          onKeyEvent: (node, event) {
            if (event is! KeyDownEvent) return KeyEventResult.ignored;
            if (event.logicalKey == LogicalKeyboardKey.escape) {
              onCancel();
              return KeyEventResult.handled;
            }
            if (_isSubmit(event)) {
              onSave();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: TextField(
            key: const Key('edit-message-field'),
            controller: controller,
            autofocus: true,
            minLines: 1,
            maxLines: 8,
            maxLength: 4000,
            buildCounter: _noCounter,
            decoration: const InputDecoration(isDense: true),
          ),
        ),
        const SizedBox(height: 4),
        Text('Enter to save, Esc to cancel', style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

/// The message box. Enter sends, Shift+Enter adds a line.
class Composer extends ConsumerStatefulWidget {
  const Composer({super.key, required this.channel});

  final Channel channel;

  @override
  ConsumerState<Composer> createState() => _ComposerState();
}

class _ComposerState extends ConsumerState<Composer> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  DateTime? _lastTypingSent;

  @override
  void didUpdateWidget(Composer old) {
    super.didUpdateWidget(old);
    if (old.channel.id != widget.channel.id) {
      _text.clear();
      _lastTypingSent = null;
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    setState(() {}); // the send button follows whether there's text
    if (value.trim().isEmpty) return;
    final now = DateTime.now();
    final last = _lastTypingSent;
    if (last == null || now.difference(last) >= TypingNotifier.sendEvery) {
      _lastTypingSent = now;
      ref.read(realtimeProvider).send(Topics.typing(widget.channel.id));
    }
  }

  void _send() {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    _text.clear();
    _lastTypingSent = null;
    setState(() {});
    ref.read(messagesProvider(widget.channel.id).notifier).send(text);
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final hasText = _text.text.trim().isNotEmpty;
    // A capsule like the Messages field: no ring on focus, an ember send button once there's text.
    final capsule = OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
      child: Focus(
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent && _isSubmit(event)) {
            _send();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: TextField(
          key: const Key('composer'),
          controller: _text,
          focusNode: _focus,
          autofocus: true,
          minLines: 1,
          maxLines: 8,
          maxLength: 4000,
          buildCounter: _noCounter,
          textInputAction: TextInputAction.newline,
          onChanged: _onChanged,
          style: TextStyle(fontSize: 15, height: 20 / 15, color: p.text),
          decoration: InputDecoration(
            hintText: 'Message #${widget.channel.name}',
            filled: true,
            fillColor: p.fill,
            contentPadding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
            border: capsule,
            enabledBorder: capsule,
            focusedBorder: capsule,
            suffixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            suffixIcon: Padding(
              padding: const EdgeInsets.all(6),
              child: Tooltip(
                message: 'Send',
                child: GestureDetector(
                  onTap: hasText ? _send : null,
                  child: MouseRegion(
                    cursor: hasText ? SystemMouseCursors.click : MouseCursor.defer,
                    child: AnimatedContainer(
                      duration: kFast,
                      curve: kEase,
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(color: hasText ? p.accent : p.raised, shape: BoxShape.circle),
                      child: Icon(LucideIcons.arrowUp, size: 16, color: hasText ? p.onAccent : p.muted),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TypingLine extends ConsumerWidget {
  const _TypingLine({required this.channelId});

  final String channelId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = describeTyping(ref.watch(typingProvider(channelId)));
    // Always the same height, so the composer doesn't jump when someone starts typing.
    return SizedBox(
      height: 28,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(40, 6, 24, 4),
        child: text == null
            ? null
            : Text(
                text,
                key: const Key('typing'),
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
      ),
    );
  }
}

bool _isSubmit(KeyDownEvent event) =>
    (event.logicalKey == LogicalKeyboardKey.enter || event.logicalKey == LogicalKeyboardKey.numpadEnter) &&
    !HardwareKeyboard.instance.isShiftPressed;

Widget? _noCounter(BuildContext context, {required int currentLength, required bool isFocused, int? maxLength}) =>
    null;
