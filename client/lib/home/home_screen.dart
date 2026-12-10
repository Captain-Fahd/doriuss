import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../auth/auth_notifier.dart';
import '../core/brand.dart';
import '../core/error_text.dart';
import '../core/theme.dart';
import '../ping.dart';
import '../servers/server_models.dart';
import '../servers/servers_notifier.dart';
import '../shell/dialogs.dart';
import 'ping_repository.dart';

/// The main pane at /home: who you are, whether the server answers, and your servers.
class HomePane extends ConsumerWidget {
  const HomePane({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final servers = ref.watch(serversProvider).value ?? const <Server>[];
    final theme = Theme.of(context);
    final p = Palette.of(context);

    Future<void> add({required bool join}) async {
      final server = await showAddServerDialog(context, join: join);
      if (server != null && context.mounted) context.go('/servers/${server.id}');
    }

    return ColoredBox(
      color: p.page,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(32, 40, 32, 40),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Home', style: theme.textTheme.headlineMedium),
                if (user != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    '${user.displayName} · @${user.username}',
                    key: const Key('home-user'),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 32),
                if (servers.isEmpty)
                  GroupedList(
                    header: 'Your servers',
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        child: Text(
                          "You're not in any servers yet. Create one, or join with a code from a friend.",
                          style: theme.textTheme.bodyMedium?.copyWith(color: p.secondary),
                        ),
                      ),
                    ],
                  )
                else
                  GroupedList(
                    header: 'Your servers',
                    inset: 60,
                    children: [
                      for (final server in servers)
                        GroupedRow(
                          height: 52,
                          leading: Avatar(seed: server.id, label: server.initials, size: 32, square: true),
                          title: Text(server.name, style: const TextStyle(fontWeight: FontWeight.w500)),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 8,
                            children: [
                              Text(
                                server.ownerId == user?.id ? 'Owner' : 'Member',
                                style: TextStyle(fontSize: 15, color: p.muted),
                              ),
                              Icon(LucideIcons.chevronRight, size: 16, color: p.muted),
                            ],
                          ),
                          onTap: () => context.go('/servers/${server.id}'),
                        ),
                    ],
                  ),
                const SizedBox(height: 24),
                GroupedList(
                  inset: 48,
                  children: [
                    GroupedRow(
                      leading: Icon(LucideIcons.plus, size: 18, color: p.accentInk),
                      title: const Text('Create a server'),
                      tinted: true,
                      onTap: () => add(join: false),
                    ),
                    GroupedRow(
                      leading: Icon(LucideIcons.ticket, size: 18, color: p.accentInk),
                      title: const Text('Join with a code'),
                      tinted: true,
                      onTap: () => add(join: true),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                const _ServerStatus(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A footnote under the lists: a dot that reflects the last ping, and a way to ping again.
class _ServerStatus extends ConsumerWidget {
  const _ServerStatus();

  static String _clock(String iso) {
    final time = DateTime.tryParse(iso)?.toLocal();
    if (time == null) return iso;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(time.hour)}:${two(time.minute)}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ping = ref.watch(pingProvider);
    final p = Palette.of(context);
    final (Color dot, String label, String? meta) = switch (ping) {
      AsyncData<Ping>(:final value) => (p.positive, 'Server reachable', 'Server time ${_clock(value.serverTime)}'),
      AsyncError(:final error) => (p.negative, describeError(error), null),
      _ => (p.muted, 'Checking the server', null),
    };
    final style = TextStyle(fontSize: 13, height: 18 / 13, color: p.secondary, fontFeatures: kTabular);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          StatusDot(color: dot, size: 6),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  WidgetSpan(
                    alignment: PlaceholderAlignment.baseline,
                    baseline: TextBaseline.alphabetic,
                    child: Text(label, key: const Key('server-status'), style: style),
                  ),
                  if (meta != null) TextSpan(text: '  ·  $meta', style: style.copyWith(color: p.muted)),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton(
            onPressed: ping.isLoading ? null : () => ref.invalidate(pingProvider),
            style: TextButton.styleFrom(textStyle: const TextStyle(fontFamily: kFont, fontSize: 13, fontWeight: FontWeight.w500)),
            child: const Text('Check again'),
          ),
        ],
      ),
    );
  }
}
