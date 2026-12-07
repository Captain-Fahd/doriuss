import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/error_text.dart';
import '../servers/server_models.dart';
import '../servers/servers_notifier.dart';

/// Right-hand column on wide windows. Presence (online/offline) arrives with real-time in Phase 3.
class MemberList extends ConsumerWidget {
  const MemberList({super.key, required this.serverId});

  final String serverId;

  static const width = 240.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(membersProvider(serverId));
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: SizedBox(
        width: width,
        child: switch (members) {
          AsyncData(:final value) => ListView(
            padding: const EdgeInsets.symmetric(vertical: 12),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Text(
                  'MEMBERS — ${value.length}',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              for (final m in value)
                ListTile(
                  dense: true,
                  leading: CircleAvatar(
                    radius: 16,
                    child: Text(m.displayName.isEmpty ? '?' : m.displayName[0].toUpperCase()),
                  ),
                  title: Text(m.displayName, overflow: TextOverflow.ellipsis),
                  subtitle: Text('@${m.username}', overflow: TextOverflow.ellipsis),
                  trailing: m.role == MemberRole.member
                      ? null
                      : Tooltip(
                          message: m.role == MemberRole.owner ? 'Server owner' : 'Admin',
                          child: Icon(
                            m.role == MemberRole.owner ? Icons.star : Icons.shield,
                            size: 16,
                            color: Colors.amber,
                          ),
                        ),
                ),
            ],
          ),
          AsyncError(:final error) => Center(child: Text(describeError(error))),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }
}
