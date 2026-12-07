import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../auth/auth_notifier.dart';
import '../channels/channel_models.dart';
import '../channels/channels_notifier.dart';
import '../core/brand.dart';
import '../core/error_text.dart';
import '../core/theme.dart';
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
      identitySeed: serverId,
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
    final p = Palette.of(context);
    return _SidebarFrame(
      header: const Wordmark(size: 22),
      body: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            const Eyebrow('HOME'),
            Text('Pick a server on the left, or add one with +.', style: TextStyle(color: p.muted, height: 1.45)),
          ],
        ),
      ),
    );
  }
}

class _SidebarFrame extends StatelessWidget {
  const _SidebarFrame({required this.header, required this.body, this.identitySeed});

  final Widget header;
  final Widget body;

  /// When set, a thin strip of the server's gradient runs along the top.
  final String? identitySeed;

  @override
  Widget build(BuildContext context) {
    final seed = identitySeed;
    return Panel(
      width: ChannelSidebar.width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (seed != null) Container(height: 4, decoration: BoxDecoration(gradient: identityGradient(seed))),
          SizedBox(
            height: seed != null ? 56 : 60,
            child: Padding(
              padding: const EdgeInsets.only(left: 18, right: 6),
              child: Align(alignment: Alignment.centerLeft, child: header),
            ),
          ),
          const Divider(),
          Expanded(child: body),
          const _UserPanel(),
        ],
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
    final text = channels.where((c) => c.type == ChannelType.text).toList();
    final voice = channels.where((c) => c.type == ChannelType.voice).toList();

    Widget section(String title, ChannelType type, int count) => _SectionHeader(
      title: title,
      count: count,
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
      padding: const EdgeInsets.symmetric(vertical: 10),
      children: [
        section('TEXT CHANNELS', ChannelType.text, text.length),
        for (final c in text) _ChannelTile(channel: c, selected: c.id == selectedId, canManage: canManage),
        const SizedBox(height: 14),
        section('VOICE CHANNELS', ChannelType.voice, voice.length),
        for (final c in voice) _ChannelTile(channel: c, selected: c.id == selectedId, canManage: canManage),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.count, this.onAdd});

  final String title;
  final int count;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 18, right: 6, bottom: 2),
      child: SizedBox(
        height: 32,
        child: Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(child: Eyebrow(title)),
                  const SizedBox(width: 6),
                  Eyebrow('$count', color: p.muted.withValues(alpha: 0.55)),
                ],
              ),
            ),
            if (onAdd != null)
              IconButton(
                tooltip: 'Create channel',
                iconSize: 18,
                visualDensity: VisualDensity.compact,
                color: p.muted,
                hoverColor: p.ember.withValues(alpha: 0.12),
                icon: const Icon(Icons.add_rounded),
                onPressed: onAdd,
              ),
          ],
        ),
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
    final p = Palette.of(context);
    final isText = channel.type == ChannelType.text;
    final tile = ListTile(
      key: Key('channel-${channel.id}'),
      dense: true,
      visualDensity: VisualDensity.compact,
      selected: selected,
      contentPadding: const EdgeInsets.only(left: 12, right: 2),
      horizontalTitleGap: 8,
      minLeadingWidth: 16,
      leading: isText
          ? Text(
              '#',
              style: TextStyle(
                fontFamily: kMonoFont,
                fontWeight: FontWeight.w600,
                fontSize: 16,
                color: selected ? p.ember : p.muted,
              ),
            )
          : Icon(Icons.graphic_eq_rounded, size: 18, color: selected ? p.tide : p.muted),
      title: Text(
        channel.name,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          fontSize: 14,
          color: selected ? p.text : p.text.withValues(alpha: 0.78),
        ),
      ),
      onTap: () => context.go('/servers/${channel.serverId}/channels/${channel.id}'),
      trailing: !canManage
          ? null
          : PopupMenuButton<bool>(
              tooltip: 'Channel options',
              iconSize: 18,
              icon: Icon(Icons.more_horiz_rounded, color: p.muted),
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
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: Stack(
        children: [
          tile,
          // Accent bar on the open channel: ember for text, tide for voice.
          AnimatedPositioned(
            duration: const Duration(milliseconds: 160),
            left: 0,
            top: 8,
            bottom: 8,
            width: selected ? 3 : 0,
            child: DecoratedBox(
              decoration: BoxDecoration(color: isText ? p.ember : p.tide, borderRadius: BorderRadius.circular(2)),
            ),
          ),
        ],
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
    return Container(
      margin: const EdgeInsets.all(8),
      padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
      decoration: BoxDecoration(color: p.raised, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              IdentityTile(seed: user.id, label: initialOf(user.displayName), size: 36, circle: true),
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  width: 13,
                  height: 13,
                  decoration: BoxDecoration(
                    color: p.tide,
                    shape: BoxShape.circle,
                    border: Border.all(color: p.raised, width: 2.5),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  user.displayName,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
                Text(
                  '@${user.username}',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: kMonoFont, fontSize: 11, color: p.muted),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Log out',
            iconSize: 19,
            color: p.muted,
            hoverColor: p.danger.withValues(alpha: 0.12),
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => ref.read(authProvider.notifier).logout(),
          ),
        ],
      ),
    );
  }
}
