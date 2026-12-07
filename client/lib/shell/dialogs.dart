import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../channels/channel_models.dart';
import '../channels/channels_notifier.dart';
import '../core/error_text.dart';
import '../core/theme.dart';
import '../servers/server_models.dart';
import '../servers/servers_notifier.dart';

/// Shared shape of the dialogs below: a form whose submit runs an async action,
/// shows a spinner while it runs, keeps the dialog open with the error on
/// failure, and pops with the action's result on success.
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
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 360,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              ...widget.fieldsBuilder(_submit),
              if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(widget.submitLabel),
        ),
      ],
    );
  }
}

String? _required(String? value, String label) => (value == null || value.trim().isEmpty) ? '$label is required' : null;

/// Create a server or join one by invite code. Returns the server, or null if cancelled.
Future<Server?> showAddServerDialog(BuildContext context) {
  return showDialog<Server>(context: context, builder: (_) => const _AddServerDialog());
}

class _AddServerDialog extends ConsumerStatefulWidget {
  const _AddServerDialog();

  @override
  ConsumerState<_AddServerDialog> createState() => _AddServerDialogState();
}

class _AddServerDialogState extends ConsumerState<_AddServerDialog> {
  final _text = TextEditingController();
  bool _join = false;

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
          segments: const [
            ButtonSegment(value: false, label: Text('Create'), icon: Icon(Icons.add)),
            ButtonSegment(value: true, label: Text('Join'), icon: Icon(Icons.login)),
          ],
          selected: {_join},
          onSelectionChanged: (s) => setState(() => _join = s.first),
        ),
        TextFormField(
          key: const Key('add-server-field'),
          controller: _text,
          autofocus: true,
          decoration: InputDecoration(
            labelText: _join ? 'Invite code' : 'Server name',
            helperText: _join ? 'Ask a member of the server for its code.' : null,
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
          segments: const [
            ButtonSegment(value: ChannelType.text, label: Text('Text'), icon: Icon(Icons.tag_rounded)),
            ButtonSegment(value: ChannelType.voice, label: Text('Voice'), icon: Icon(Icons.graphic_eq_rounded)),
          ],
          selected: {_type},
          onSelectionChanged: (s) => setState(() => _type = s.first),
        ),
        TextFormField(
          key: const Key('channel-name-field'),
          controller: _name,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Channel name',
            prefixIcon: Icon(_type == ChannelType.text ? Icons.tag_rounded : Icons.graphic_eq_rounded),
          ),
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
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Shows the invite code with a copy button; managers can also reset it.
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
  String? _error;

  Future<void> _reset() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(serversProvider.notifier).resetInvite(widget.serverId);
    } catch (e) {
      _error = describeError(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final server = ref.watch(serverProvider(widget.serverId));
    final canManage = ref.watch(canManageServerProvider(widget.serverId));
    if (server == null) return const SizedBox.shrink();

    return AlertDialog(
      title: Text('Invite people to ${server.name}'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            const Text('Share this invite code. Anyone with it can join.'),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
              decoration: BoxDecoration(
                color: Palette.of(context).raised,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Palette.of(context).line),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      server.inviteCode,
                      key: const Key('invite-code'),
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontFamily: kMonoFont,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 2,
                        color: Palette.of(context).ember,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy',
                    icon: const Icon(Icons.copy),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: server.inviteCode));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Invite code copied')));
                      }
                    },
                  ),
                ],
              ),
            ),
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ),
      ),
      actions: [
        if (canManage) TextButton(onPressed: _busy ? null : _reset, child: const Text('Reset code')),
        FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done')),
      ],
    );
  }
}
