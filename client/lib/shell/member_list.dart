import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../auth/auth_notifier.dart';
import '../core/brand.dart';
import '../core/error_text.dart';
import '../core/theme.dart';
import '../servers/presence_notifier.dart';
import '../servers/server_models.dart';
import '../servers/server_repository.dart';
import '../servers/servers_notifier.dart';
import 'dialogs.dart';

/// Right-hand column on wide windows: members, online first, with a dot for who is online.
class MemberList extends ConsumerWidget {
  const MemberList({super.key, required this.serverId});

  final String serverId;

  static const width = 240.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Palette.of(context);
    return ColoredBox(
      color: p.deep,
      child: SizedBox(
        width: width,
        child: MemberListView(serverId: serverId, padding: const EdgeInsets.fromLTRB(16, 12, 16, 16)),
      ),
    );
  }
}

/// The members of a server, online first, each with a menu of what the signed-in user may do to
/// them. Used by [MemberList] and the Members dialog.
class MemberListView extends ConsumerWidget {
  const MemberListView({super.key, required this.serverId, this.padding = EdgeInsets.zero, this.shrinkWrap = false});

  final String serverId;
  final EdgeInsets padding;
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(membersProvider(serverId));
    final online = ref.watch(presenceProvider(serverId)).value ?? const <String>{};
    // While a live update refetches, keep showing the previous list instead of a spinner.
    final list = members.value;
    if (list == null) {
      return members.hasError
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: Text(describeError(members.error!), style: Theme.of(context).textTheme.bodySmall),
            )
          : const Center(child: SizedBox.square(dimension: 16, child: CircularProgressIndicator()));
    }
    return ListView(
      padding: padding,
      shrinkWrap: shrinkWrap,
      children: [
        SectionLabel('Members', count: list.length, countKey: const Key('member-count')),
        // Online first, each group in join order.
        for (final m in [
          ...list.where((m) => online.contains(m.userId)),
          ...list.where((m) => !online.contains(m.userId)),
        ])
          MemberRow(serverId: serverId, member: m, online: online.contains(m.userId)),
      ],
    );
  }
}

enum _MemberAction { makeAdmin, removeAdmin, makeOwner, remove }

class MemberRow extends ConsumerStatefulWidget {
  const MemberRow({super.key, required this.serverId, required this.member, required this.online});

  final String serverId;
  final Member member;
  final bool online;

  @override
  ConsumerState<MemberRow> createState() => _MemberRowState();
}

class _MemberRowState extends ConsumerState<MemberRow> {
  bool _hover = false;

  List<_MemberAction> _actions() {
    final me = ref.watch(currentUserProvider)?.id;
    final myRole = ref.watch(myRoleProvider(widget.serverId));
    final m = widget.member;
    if (myRole == null || m.userId == me) return const [];
    return [
      if (myRole == MemberRole.owner && m.role == MemberRole.member) _MemberAction.makeAdmin,
      if (myRole == MemberRole.owner && m.role == MemberRole.admin) _MemberAction.removeAdmin,
      if (myRole == MemberRole.owner) _MemberAction.makeOwner,
      if (myRole.canRemove(m.role)) _MemberAction.remove,
    ];
  }

  Future<void> _run(_MemberAction action) async {
    final m = widget.member;
    final serverId = widget.serverId;
    final repo = ref.read(serverRepositoryProvider);
    final serverName = ref.read(serverProvider(serverId))?.name ?? 'the server';
    final messenger = ScaffoldMessenger.of(context);
    try {
      switch (action) {
        case _MemberAction.makeAdmin:
          await repo.setRole(serverId, m.userId, MemberRole.admin);
        case _MemberAction.removeAdmin:
          await repo.setRole(serverId, m.userId, MemberRole.member);
        case _MemberAction.makeOwner:
          if (!await confirm(
            context,
            title: 'Make ${m.displayName} the owner?',
            message: '$serverName becomes theirs. You stay on as an admin, and only they can undo this.',
            action: 'Transfer ownership',
          )) {
            return;
          }
          await ref.read(serversProvider.notifier).transferOwnership(serverId, m.userId);
        case _MemberAction.remove:
          if (!await confirm(
            context,
            title: 'Remove ${m.displayName}?',
            message: 'They leave $serverName and any call in it at once. '
                'They can come back with an invite, so reset the code if that matters.',
            action: 'Remove',
          )) {
            return;
          }
          await repo.removeMember(serverId, m.userId);
      }
      ref.invalidate(membersProvider(serverId));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(describeError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final m = widget.member;
    final actions = _actions();
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Opacity(
        opacity: widget.online ? 1 : 0.5,
        child: SizedBox(
          height: 40,
          child: Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Avatar(seed: m.userId, label: initialOf(m.displayName), size: 28),
                  if (widget.online)
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        key: Key('online-${m.userId}'),
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(color: p.deep, shape: BoxShape.circle),
                        child: StatusDot(color: p.positive),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  m.displayName,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, color: p.text),
                ),
              ),
              if (m.role != MemberRole.member)
                Text(m.role.label, key: Key('role-${m.userId}'), style: TextStyle(fontSize: 13, color: p.muted)),
              if (actions.isNotEmpty)
                // Kept in the tree (for keyboard and tests), visible on hover.
                AnimatedOpacity(
                  opacity: _hover ? 1 : 0.35,
                  duration: kFast,
                  curve: kEase,
                  child: SizedBox.square(
                    dimension: 28,
                    child: PopupMenuButton<_MemberAction>(
                      key: Key('member-menu-${m.userId}'),
                      tooltip: 'Manage ${m.displayName}',
                      padding: EdgeInsets.zero,
                      iconSize: 16,
                      icon: Icon(LucideIcons.ellipsis, color: p.muted),
                      onSelected: _run,
                      itemBuilder: (_) => [
                        for (final a in actions)
                          PopupMenuItem(
                            value: a,
                            height: 36,
                            child: Text(
                              switch (a) {
                                _MemberAction.makeAdmin => 'Make admin',
                                _MemberAction.removeAdmin => 'Remove admin',
                                _MemberAction.makeOwner => 'Transfer ownership',
                                _MemberAction.remove => 'Remove from server',
                              },
                              style: TextStyle(color: a == _MemberAction.remove ? p.negative : p.text),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The member list in a dialog, for windows too narrow to show it beside the channel.
Future<void> showMembersDialog(BuildContext context, String serverId) {
  return showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      child: SizedBox(
        width: 400,
        height: 480,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: MemberListView(serverId: serverId, padding: const EdgeInsets.fromLTRB(24, 20, 16, 8))),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
              child: Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done')),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
