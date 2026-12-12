import '../voice/voice_pane.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../auth/auth_notifier.dart';
import '../channels/channel_models.dart';
import '../channels/channels_notifier.dart';
import '../core/brand.dart';
import '../core/error_text.dart';
import '../core/theme.dart';
import '../servers/servers_notifier.dart';
import 'account_dialog.dart';
import 'dialogs.dart';
import 'member_list.dart';

/// The channel to show when the URL names none (or one that no longer exists):
/// the first text channel, else the first channel.
Channel? effectiveChannel(List<Channel> channels, String? channelId) {
  return channels.where((c) => c.id == channelId).firstOrNull ??
      channels.where((c) => c.type == ChannelType.text).firstOrNull ??
      channels.firstOrNull;
}

IconData channelIcon(ChannelType type) => type == ChannelType.text ? LucideIcons.hash : LucideIcons.audioLines;

/// Second column: the server's name and menu, its channels, and the user panel.
class ChannelSidebar extends ConsumerWidget {
  const ChannelSidebar({super.key, required this.serverId, required this.channelId});

  final String serverId;
  final String? channelId;

  static const width = 256.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final server = ref.watch(serverProvider(serverId));
    final channels = ref.watch(channelsProvider(serverId));
    final canManage = ref.watch(canManageServerProvider(serverId));
    final isOwner = ref.watch(isOwnerProvider(serverId));

    return _SidebarFrame(
      header: server == null
          ? const SizedBox.shrink()
          : _ServerMenu(serverId: serverId, name: server.name, canManage: canManage, isOwner: isOwner),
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
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Text(describeError(error), style: Theme.of(context).textTheme.bodySmall),
              OutlinedButton(onPressed: () => ref.invalidate(channelsProvider(serverId)), child: const Text('Retry')),
            ],
          ),
        ),
        _ => const Center(child: SizedBox.square(dimension: 16, child: CircularProgressIndicator())),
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
      header: const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Wordmark()),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Text('Pick a server on the left, or add one with +', style: Theme.of(context).textTheme.bodySmall),
      ),
    );
  }
}

class _SidebarFrame extends StatelessWidget {
  const _SidebarFrame({required this.header, required this.body});

  final Widget header;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Material(
      color: p.deep,
      child: SizedBox(
        width: ChannelSidebar.width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 56,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Align(alignment: Alignment.centerLeft, child: header),
              ),
            ),
            const Divider(),
            Expanded(child: body),
            const VoiceBar(),
            const Divider(),
            const _UserPanel(),
          ],
        ),
      ),
    );
  }
}

enum _ServerAction { invite, members, rename, delete, leave }

class _ServerMenu extends ConsumerWidget {
  const _ServerMenu({required this.serverId, required this.name, required this.canManage, required this.isOwner});

  final String serverId;
  final String name;
  final bool canManage;
  final bool isOwner;

  Future<void> _run(BuildContext context, WidgetRef ref, _ServerAction action) async {
    final servers = ref.read(serversProvider.notifier);
    switch (action) {
      case _ServerAction.invite:
        await showInviteDialog(context, serverId);
      case _ServerAction.members:
        await showMembersDialog(context, serverId);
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
    final p = Palette.of(context);
    PopupMenuItem<_ServerAction> item(_ServerAction value, IconData icon, String label, {bool danger = false}) =>
        PopupMenuItem(
          value: value,
          height: 36,
          child: Row(
            spacing: 8,
            children: [
              Icon(icon, size: 16, color: danger ? p.negative : p.secondary),
              Text(label, style: TextStyle(color: danger ? p.negative : p.text)),
            ],
          ),
        );

    return PopupMenuButton<_ServerAction>(
      tooltip: 'Server menu',
      offset: const Offset(0, 44),
      onSelected: (a) => _run(context, ref, a),
      itemBuilder: (_) => [
        item(_ServerAction.invite, LucideIcons.userPlus, 'Invite people'),
        item(_ServerAction.members, LucideIcons.users, 'Members'),
        if (canManage) item(_ServerAction.rename, LucideIcons.pencil, 'Rename server'),
        // Only the owner can delete; everyone else, admins included, can leave.
        if (isOwner)
          item(_ServerAction.delete, LucideIcons.trash2, 'Delete server', danger: true)
        else
          item(_ServerAction.leave, LucideIcons.logOut, 'Leave server', danger: true),
      ],
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 8),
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
            Icon(LucideIcons.chevronsUpDown, size: 16, color: p.muted),
          ],
        ),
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
    final text = channels.where((c) => c.type == ChannelType.text).toList();
    final voice = channels.where((c) => c.type == ChannelType.voice).toList();

    Widget section(String title, ChannelType type) => Padding(
      padding: const EdgeInsets.only(left: 8),
      child: SectionLabel(
        title,
        trailing: canManage
            ? IconButton(
                tooltip: 'Create channel',
                icon: const Icon(LucideIcons.plus),
                onPressed: () async {
                  final channel = await showCreateChannelDialog(context, serverId, type);
                  if (channel != null && context.mounted) {
                    context.go('/servers/$serverId/channels/${channel.id}');
                  }
                },
              )
            : null,
      ),
    );

    // Section label: 16 above (8 for the first), its rows right under it, 2 between rows.
    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
      children: [
        section('Text channels', ChannelType.text),
        for (final c in text) _ChannelTile(channel: c, selected: c.id == selectedId, canManage: canManage),
        const SizedBox(height: 16),
        section('Voice channels', ChannelType.voice),
        for (final c in voice) ...[
          _ChannelTile(channel: c, selected: c.id == selectedId, canManage: canManage),
          VoiceRosterRows(channel: c),
        ],
      ],
    );
  }
}

class _ChannelTile extends ConsumerStatefulWidget {
  const _ChannelTile({required this.channel, required this.selected, required this.canManage});

  final Channel channel;
  final bool selected;
  final bool canManage;

  @override
  ConsumerState<_ChannelTile> createState() => _ChannelTileState();
}

class _ChannelTileState extends ConsumerState<_ChannelTile> {
  bool _hover = false;

  Future<void> _option(bool rename) async {
    final channel = widget.channel;
    final notifier = ref.read(channelsProvider(channel.serverId).notifier);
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
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(describeError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final channel = widget.channel;
    final selected = widget.selected;
    final background = selected ? p.raised : (_hover ? p.text.withValues(alpha: 0.04) : Colors.transparent);

    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          key: Key('channel-${channel.id}'),
          behavior: HitTestBehavior.opaque,
          onTap: () => context.go('/servers/${channel.serverId}/channels/${channel.id}'),
          child: AnimatedContainer(
            duration: kFast,
            curve: kEase,
            height: 36,
            padding: const EdgeInsets.only(left: 8, right: 4),
            decoration: ShapeDecoration(color: background, shape: continuous(kRadiusRow)),
            child: Row(
              children: [
                Icon(channelIcon(channel.type), size: 16, color: selected ? p.text : p.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    channel.name,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                      color: selected || _hover ? p.text : p.secondary,
                    ),
                  ),
                ),
                if (widget.canManage)
                  // Kept in the tree (for keyboard and tests) but only visible when it's useful.
                  AnimatedOpacity(
                    opacity: selected || _hover ? 1 : 0,
                    duration: kFast,
                    curve: kEase,
                    child: SizedBox.square(
                      dimension: 24,
                      child: PopupMenuButton<bool>(
                        tooltip: 'Channel options',
                        padding: EdgeInsets.zero,
                        iconSize: 16,
                        icon: Icon(LucideIcons.ellipsis, color: p.muted),
                        onSelected: _option,
                        itemBuilder: (_) => [
                          const PopupMenuItem(value: true, height: 36, child: Text('Rename')),
                          PopupMenuItem(
                            value: false,
                            height: 36,
                            child: Text('Delete', style: TextStyle(color: p.negative)),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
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
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Row(
        children: [
          Avatar(seed: user.id, label: initialOf(user.displayName), size: 32),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  user.displayName,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, height: 20 / 15, fontWeight: FontWeight.w500, color: p.text),
                ),
                Text(
                  '@${user.username}',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, height: 16 / 13, color: p.muted),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Account',
            icon: const Icon(LucideIcons.settings),
            onPressed: () => showAccountDialog(context),
          ),
          IconButton(
            tooltip: 'Log out',
            icon: const Icon(LucideIcons.logOut),
            onPressed: () => ref.read(authProvider.notifier).logout(),
          ),
        ],
      ),
    );
  }
}
