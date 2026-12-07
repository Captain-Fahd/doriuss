import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../channels/channel_models.dart';
import '../channels/channels_notifier.dart';
import '../core/brand.dart';
import '../core/error_text.dart';
import '../core/theme.dart';
import '../servers/server_models.dart';
import '../servers/servers_notifier.dart';

/// Shared shape of the form dialogs below: a submit that runs an async action,
/// a spinner while it runs, the error inline on failure, and a pop with the
/// action's result on success.
class _ActionDialog<T> extends StatefulWidget {
  const _ActionDialog({
    required this.title,
    required this.submitLabel,
    required this.fieldsBuilder,
    required this.action,
  });

  final String title;
  final String submitLabel;
  final List<Widget> Function(VoidCallback submit) fieldsBuilder;
  final Future<T> Function() action;

  @override
  State<_ActionDialog<T>> createState() => _ActionDialogState<T>();
}

class _ActionDialogState<T> extends State<_ActionDialog<T>> {
  final _formKey = GlobalKey<FormState>();
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.action();
      if (mounted) Navigator.of(context).pop(result);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = describeError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return AlertDialog(
      title: Text(widget.title),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
      actionsPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      content: SizedBox(
        width: 360,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              ...widget.fieldsBuilder(_submit),
              if (_error != null) Text(_error!, style: TextStyle(fontSize: 13, color: p.negative)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator())
              : Text(widget.submitLabel),
        ),
      ],
    );
  }
}

String? _required(String? value, String label) => (value == null || value.trim().isEmpty) ? '$label is required' : null;

/// Create a server, or join one by invite code. Returns the server, or null if cancelled.
Future<Server?> showAddServerDialog(BuildContext context, {bool join = false}) {
  return showDialog<Server>(
    context: context,
    builder: (_) => _AddServerDialog(join: join),
  );
}

class _AddServerDialog extends ConsumerStatefulWidget {
  const _AddServerDialog({required this.join});

  final bool join;

  @override
  ConsumerState<_AddServerDialog> createState() => _AddServerDialogState();
}

class _AddServerDialogState extends ConsumerState<_AddServerDialog> {
  final _text = TextEditingController();
  late bool _join = widget.join;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final servers = ref.read(serversProvider.notifier);
    return _ActionDialog<Server>(
      title: _join ? 'Join a server' : 'Create a server',
      submitLabel: _join ? 'Join' : 'Create',
      action: () => _join ? servers.join(_text.text) : servers.create(_text.text),
      fieldsBuilder: (submit) => [
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, label: Text('Create')),
            ButtonSegment(value: true, label: Text('Join')),
          ],
          selected: {_join},
          onSelectionChanged: (s) => setState(() => _join = s.first),
        ),
        TextFormField(
          key: const Key('add-server-field'),
          controller: _text,
          autofocus: true,
          style: _join ? const TextStyle(fontFamily: kMono, fontSize: 14) : null,
          decoration: InputDecoration(
            labelText: _join ? 'Invite code' : 'Server name',
            helperText: _join ? 'Ask a member of the server for its code' : null,
          ),
          maxLength: _join ? null : 100,
          onFieldSubmitted: (_) => submit(),
          validator: (v) => _required(v, _join ? 'Invite code' : 'Server name'),
        ),
      ],
    );
  }
}

/// Returns the new channel, or null if cancelled.
Future<Channel?> showCreateChannelDialog(BuildContext context, String serverId, ChannelType initialType) {
  return showDialog<Channel>(
    context: context,
    builder: (_) => _CreateChannelDialog(serverId: serverId, initialType: initialType),
  );
}

class _CreateChannelDialog extends ConsumerStatefulWidget {
  const _CreateChannelDialog({required this.serverId, required this.initialType});

  final String serverId;
  final ChannelType initialType;

  @override
  ConsumerState<_CreateChannelDialog> createState() => _CreateChannelDialogState();
}

class _CreateChannelDialogState extends ConsumerState<_CreateChannelDialog> {
  final _name = TextEditingController();
  late ChannelType _type = widget.initialType;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _ActionDialog<Channel>(
      title: 'Create channel',
      submitLabel: 'Create',
      action: () => ref.read(channelsProvider(widget.serverId).notifier).create(_name.text, _type),
      fieldsBuilder: (submit) => [
        SegmentedButton<ChannelType>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: ChannelType.text, label: Text('Text'), icon: Icon(LucideIcons.hash)),
            ButtonSegment(value: ChannelType.voice, label: Text('Voice'), icon: Icon(LucideIcons.audioLines)),
          ],
          selected: {_type},
          onSelectionChanged: (s) => setState(() => _type = s.first),
        ),
        TextFormField(
          key: const Key('channel-name-field'),
          controller: _name,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Channel name'),
          maxLength: 100,
          onFieldSubmitted: (_) => submit(),
          validator: (v) => _required(v, 'Channel name'),
        ),
      ],
    );
  }
}

/// A one-field rename. Returns true if saved.
Future<bool?> showRenameDialog(
  BuildContext context, {
  required String title,
  required String initial,
  required Future<void> Function(String name) save,
}) {
  final controller = TextEditingController(text: initial);
  return showDialog<bool>(
    context: context,
    builder: (_) => _ActionDialog<bool>(
      title: title,
      submitLabel: 'Save',
      action: () async {
        await save(controller.text);
        return true;
      },
      fieldsBuilder: (submit) => [
        TextFormField(
          key: const Key('rename-field'),
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Name'),
          maxLength: 100,
          onFieldSubmitted: (_) => submit(),
          validator: (v) => _required(v, 'Name'),
        ),
      ],
    ),
  ).whenComplete(controller.dispose);
}

/// Asks before something destructive. Returns true to go ahead.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async {
  final p = Palette.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
      actionsPadding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      content: SizedBox(width: 360, child: Text(message)),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
        FilledButton(
          style: ButtonStyle(
            backgroundColor: WidgetStatePropertyAll(p.negative),
            foregroundColor: const WidgetStatePropertyAll(Colors.white),
          ),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// The server's invite as a paper card, with copy (and reset, for managers).
Future<void> showInviteDialog(BuildContext context, String serverId) {
  return showDialog<void>(
    context: context,
    builder: (_) => _InviteDialog(serverId: serverId),
  );
}

class _InviteDialog extends ConsumerStatefulWidget {
  const _InviteDialog({required this.serverId});

  final String serverId;

  @override
  ConsumerState<_InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends ConsumerState<_InviteDialog> {
  bool _busy = false;
  bool _copied = false;
  String? _error;

  Future<void> _reset() async {
    setState(() {
      _busy = true;
      _error = null;
      _copied = false;
    });
    try {
      await ref.read(serversProvider.notifier).resetInvite(widget.serverId);
    } catch (e) {
      _error = describeError(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _copy(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final server = ref.watch(serverProvider(widget.serverId));
    final canManage = ref.watch(canManageServerProvider(widget.serverId));
    if (server == null) return const SizedBox.shrink();
    final p = Palette.of(context);

    return Dialog(
      child: SizedBox(
        width: 424,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Invite people', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text('Anyone with this code can join ${server.name}', style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 24),
              Center(
                child: InviteCard(
                  serverId: server.id,
                  serverName: server.name,
                  code: server.inviteCode,
                  detail: 'Text and voice channels',
                  codeKey: const Key('invite-code'),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(_error!, style: TextStyle(fontSize: 13, color: p.negative)),
              ],
              const SizedBox(height: 24),
              OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: 8,
                overflowSpacing: 8,
                overflowAlignment: OverflowBarAlignment.end,
                children: [
                  if (canManage)
                    TextButton.icon(
                      onPressed: _busy ? null : _reset,
                      icon: const Icon(LucideIcons.rotateCcw, size: 16),
                      label: const Text('Reset code'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => _copy(server.inviteCode),
                    icon: Icon(_copied ? LucideIcons.check : LucideIcons.copy, size: 16),
                    label: Text(_copied ? 'Copied' : 'Copy code'),
                  ),
                  FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
