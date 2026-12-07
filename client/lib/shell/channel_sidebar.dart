import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../auth/auth_notifier.dart';
import '../channels/channel_models.dart';
import '../channels/channels_notifier.dart';
import '../core/error_text.dart';
import '../servers/servers_notifier.dart';
import 'dialogs.dart';

/// The channel to show when the URL names none (or one that no longer exists):
/// the first text channel, else the first channel.
Channel? effectiveChannel(List<Channel> channels, String? channelId) {
  return channels.where((c) => c.id == channelId).firstOrNull ??
      channels.where((c) => c.type == ChannelType.text).firstOrNull ??
      channels.firstOrNull;
}

/// Second column: the server's name and menu, its channels, and the user panel.
class ChannelSidebar extends ConsumerWidget {
  const ChannelSidebar({super.key, required this.serverId, required this.channelId});

  final String serverId;
  final String? channelId;

  static const width = 240.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final server = ref.watch(serverProvider(serverId));
    final channels = ref.watch(channelsProvider(serverId));
    final canManage = ref.watch(canManageServerProvider(serverId));

    return _SidebarFrame(
      header: server == null
          ? const SizedBox.shrink()
          : _ServerMenu(serverId: serverId, name: server.name, canManage: canManage),
      body: switch (channels) {
        AsyncData(:final value) => _ChannelList(
          serverId: serverId,
          channels: value,
          selectedId: effectiveChannel(value, channelId)?.id,
          canManage: canManage,
        ),
        AsyncError(:final error) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Text(describeError(error)),
              TextButton(onPressed: () => ref.invalidate(channelsProvider(serverId)), child: const Text('Retry')),
            ],
          ),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

/// The sidebar on the home screen, where no server is selected.
class HomeSidebar extends StatelessWidget {
  const HomeSidebar({super.key});

  @override
  Widget build(BuildContext context) {
    return _SidebarFrame(
      header: Text('Home', style: Theme.of(context).textTheme.titleMedium),
      body: const Padding(padding: EdgeInsets.all(16), child: Text('Pick a server on the left, or add one with +.')),
    );
  }
}

class _SidebarFrame extends StatelessWidget {
  const _SidebarFrame({required this.header, required this.body});

  final Widget header;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    // Material, not a coloured Container, so the ListTiles' highlight and ink show through.
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: SizedBox(
        width: ChannelSidebar.width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 56,
              child: Padding(
                padding: const EdgeInsets.only(left: 16, right: 4),
                child: Align(alignment: Alignment.centerLeft, child: header),
              ),
            ),
            const Divider(height: 1),
            Expanded(child: body),
            const _UserPanel(),
          ],
        ),
      ),
    );
  }
}

enum _ServerAction { invite, rename, delete, leave }

class _ServerMenu extends ConsumerWidget {
  const _ServerMenu({required this.serverId, required this.name, required this.canManage});

  final String serverId;
  final String name;
  final bool canManage;

  Future<void> _run(BuildContext context, WidgetRef ref, _ServerAction action) async {
    final servers = ref.read(serversProvider.notifier);
    switch (action) {
      case _ServerAction.invite:
        await showInviteDialog(context, serverId);
      case _ServerAction.rename:
        await showRenameDialog(
          context,
          title: 'Rename server',
          initial: name,
          save: (n) => servers.rename(serverId, n),
        );
      case _ServerAction.delete:
        if (await confirm(
          context,
          title: 'Delete $name?',
          message: 'Every channel in it goes too. This cannot be undone.',
          action: 'Delete server',
        )) {
          if (context.mounted) await _thenHome(context, () => servers.delete(serverId));
        }
      case _ServerAction.leave:
        if (await confirm(
          context,
          title: 'Leave $name?',
          message: "You'll need a new invite to rejoin.",
          action: 'Leave server',
        )) {
          if (context.mounted) await _thenHome(context, () => servers.leave(serverId));
        }
    }
  }

  /// Navigate first, so the screen doesn't flash "server not found" when it leaves the list.
  static Future<void> _thenHome(BuildContext context, Future<void> Function() action) async {
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    try {
      await action();
      router.go('/home');
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(describeError(e))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<_ServerAction>(
      tooltip: 'Server menu',
      onSelected: (a) => _run(context, ref, a),
      itemBuilder: (_) => [
        const PopupMenuItem(value: _ServerAction.invite, child: Text('Invite people')),
        if (canManage) const PopupMenuItem(value: _ServerAction.rename, child: Text('Rename server')),
        if (canManage)
          const PopupMenuItem(value: _ServerAction.delete, child: Text('Delete server'))
        else
          const PopupMenuItem(value: _ServerAction.leave, child: Text('Leave server')),
      ],
      child: Row(
        children: [
          Expanded(
            child: Text(
              name,
              key: const Key('server-name'),
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const Icon(Icons.expand_more),
          const SizedBox(width: 8),
        ],
      ),
    );
  }
}

class _ChannelList extends StatelessWidget {
  const _ChannelList({
    required this.serverId,
    required this.channels,
    required this.selectedId,
    required this.canManage,
  });

  final String serverId;
  final List<Channel> channels;
  final String? selectedId;
  final bool canManage;

  @override
  Widget build(BuildContext context) {
    Widget section(String title, ChannelType type) => _SectionHeader(
      title: title,
      onAdd: canManage
          ? () async {
              final channel = await showCreateChannelDialog(context, serverId, type);
              if (channel != null && context.mounted) {
                context.go('/servers/$serverId/channels/${channel.id}');
              }
            }
          : null,
    );

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        section('TEXT CHANNELS', ChannelType.text),
        for (final c in channels.where((c) => c.type == ChannelType.text))
          _ChannelTile(channel: c, selected: c.id == selectedId, canManage: canManage),
        const SizedBox(height: 12),
        section('VOICE CHANNELS', ChannelType.voice),
        for (final c in channels.where((c) => c.type == ChannelType.voice))
          _ChannelTile(channel: c, selected: c.id == selectedId, canManage: canManage),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.onAdd});

  final String title;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.bold);
    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 4),
      child: Row(
        children: [
          Expanded(child: Text(title, style: style)),
          if (onAdd != null)
            IconButton(
              tooltip: 'Create channel',
              iconSize: 18,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.add),
              onPressed: onAdd,
            ),
        ],
      ),
    );
  }
}

class _ChannelTile extends ConsumerWidget {
  const _ChannelTile({required this.channel, required this.selected, required this.canManage});

  final Channel channel;
  final bool selected;
  final bool canManage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(channelsProvider(channel.serverId).notifier);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: ListTile(
        key: Key('channel-${channel.id}'),
        dense: true,
        visualDensity: VisualDensity.compact,
        selected: selected,
        selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        leading: Icon(channel.type == ChannelType.text ? Icons.tag : Icons.volume_up, size: 20),
        minLeadingWidth: 20,
        title: Text(channel.name, overflow: TextOverflow.ellipsis),
        onTap: () => context.go('/servers/${channel.serverId}/channels/${channel.id}'),
        trailing: !canManage
            ? null
            : PopupMenuButton<bool>(
                tooltip: 'Channel options',
                iconSize: 18,
                onSelected: (rename) async {
                  if (rename) {
                    await showRenameDialog(
                      context,
                      title: 'Rename channel',
                      initial: channel.name,
                      save: (n) => notifier.rename(channel.id, n),
                    );
                  } else if (await confirm(
                    context,
                    title: 'Delete ${channel.name}?',
                    message: 'This cannot be undone.',
                    action: 'Delete channel',
                  )) {
                    try {
                      await notifier.delete(channel.id);
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(describeError(e))));
                      }
                    }
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: true, child: Text('Rename')),
                  PopupMenuItem(value: false, child: Text('Delete')),
                ],
              ),
      ),
    );
  }
}

/// Bottom of the sidebar: who you are, and log out.
class _UserPanel extends ConsumerWidget {
  const _UserPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    if (user == null) return const SizedBox.shrink();
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: ListTile(
        leading: CircleAvatar(child: Text(user.displayName.isEmpty ? '?' : user.displayName[0].toUpperCase())),
        title: Text(user.displayName, overflow: TextOverflow.ellipsis),
        subtitle: Text('@${user.username}', overflow: TextOverflow.ellipsis),
        trailing: IconButton(
          tooltip: 'Log out',
          icon: const Icon(Icons.logout),
          onPressed: () => ref.read(authProvider.notifier).logout(),
        ),
      ),
    );
  }
}
