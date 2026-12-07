import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/brand.dart';
import '../core/error_text.dart';
import '../core/theme.dart';
import '../servers/server_models.dart';
import '../servers/servers_notifier.dart';

/// Right-hand panel on wide windows. Presence (online/offline) arrives with real-time in Phase 3.
class MemberList extends ConsumerWidget {
  const MemberList({super.key, required this.serverId});

  final String serverId;

  static const width = 236.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(membersProvider(serverId));
    final p = Palette.of(context);
    return Panel(
      width: width,
      child: switch (members) {
        AsyncData(:final value) => ListView(
          padding: const EdgeInsets.fromLTRB(8, 14, 8, 14),
          children: [
            Padding(padding: const EdgeInsets.fromLTRB(10, 4, 10, 8), child: Eyebrow('MEMBERS — ${value.length}')),
            for (final m in value)
              ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                leading: IdentityTile(seed: m.userId, label: initialOf(m.displayName), size: 32, circle: true),
                title: Text(
                  m.displayName,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '@${m.username}',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: kMonoFont, fontSize: 11, color: p.muted),
                ),
                trailing: m.role == MemberRole.member ? null : _RoleBadge(role: m.role),
              ),
          ],
        ),
        AsyncError(:final error) => Center(child: Text(describeError(error))),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _RoleBadge extends StatelessWidget {
  const _RoleBadge({required this.role});

  final MemberRole role;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final owner = role == MemberRole.owner;
    final color = owner ? p.amber : p.tide;
    return Tooltip(
      message: owner ? 'Server owner' : 'Admin',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(6)),
        child: Text(
          owner ? 'OWNER' : 'ADMIN',
          style: TextStyle(
            fontFamily: kMonoFont,
            fontWeight: FontWeight.w600,
            fontSize: 9.5,
            letterSpacing: 1,
            color: color,
          ),
        ),
      ),
    );
  }
}
