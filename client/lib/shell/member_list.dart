import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/brand.dart';
import '../core/error_text.dart';
import '../core/theme.dart';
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
    final p = Palette.of(context);
    return ColoredBox(
      color: p.deep,
      child: SizedBox(
        width: width,
        child: switch (members) {
          AsyncData(:final value) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              SectionLabel('Members', count: value.length, countKey: const Key('member-count')),
              for (final m in value)
                SizedBox(
                  height: 40,
                  child: Row(
                    children: [
                      Avatar(seed: m.userId, label: initialOf(m.displayName), size: 28),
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
            ],
          ),
          AsyncError(:final error) => Padding(
            padding: const EdgeInsets.all(16),
            child: Text(describeError(error), style: Theme.of(context).textTheme.bodySmall),
          ),
          _ => const Center(child: SizedBox.square(dimension: 16, child: CircularProgressIndicator())),
        },
      ),
    );
  }
}
