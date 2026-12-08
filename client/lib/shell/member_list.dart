import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/brand.dart';
import '../core/error_text.dart';
import '../core/theme.dart';
import '../servers/presence_notifier.dart';
import '../servers/server_models.dart';
import '../servers/servers_notifier.dart';

/// Right-hand column on wide windows: members, online first, with a dot for who is online.
class MemberList extends ConsumerWidget {
  const MemberList({super.key, required this.serverId});

  final String serverId;

  static const width = 240.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(membersProvider(serverId));
    final online = ref.watch(presenceProvider(serverId)).value ?? const <String>{};
    final p = Palette.of(context);
    // While a live update refetches, keep showing the previous list instead of a spinner.
    final list = members.value;
    return ColoredBox(
      color: p.deep,
      child: SizedBox(
        width: width,
        child: list != null
            ? ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                children: [
                  SectionLabel('Members', count: list.length, countKey: const Key('member-count')),
                  // Online first, each group in join order.
                  for (final m in [
                    ...list.where((m) => online.contains(m.userId)),
                    ...list.where((m) => !online.contains(m.userId)),
                  ])
                    _MemberRow(member: m, online: online.contains(m.userId)),
                ],
              )
            : members.hasError
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(describeError(members.error!), style: Theme.of(context).textTheme.bodySmall),
                  )
                : const Center(child: SizedBox.square(dimension: 16, child: CircularProgressIndicator())),
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.member, required this.online});

  final Member member;
  final bool online;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final m = member;
    return Opacity(
      opacity: online ? 1 : 0.55,
      child: SizedBox(
        height: 40,
        child: Row(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Avatar(seed: m.userId, label: initialOf(m.displayName), size: 28),
                if (online)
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
                style: TextStyle(fontSize: 14, color: p.text),
              ),
            ),
            if (m.role != MemberRole.member)
              Text(
                m.role == MemberRole.owner ? 'Owner' : 'Admin',
                style: TextStyle(fontSize: 12, color: p.muted),
              ),
          ],
        ),
      ),
    );
  }
}
