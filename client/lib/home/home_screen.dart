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

    Future<void> add({required bool join}) async {
      final server = await showAddServerDialog(context, join: join);
      if (server != null && context.mounted) context.go('/servers/${server.id}');
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(32, 40, 32, 40),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Home', style: theme.textTheme.headlineMedium),
              if (user != null) ...[
                const SizedBox(height: 8),
                Text(
                  '${user.displayName} · @${user.username}',
                  key: const Key('home-user'),
                  style: theme.textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 24),
              const _ServerStatus(),
              const SizedBox(height: 40),
              SectionLabel('Your servers', count: servers.length),
              const SizedBox(height: 4),
              if (servers.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    "You're not in any servers yet. Create one, or join with a code from a friend.",
                    style: theme.textTheme.bodySmall,
                  ),
                )
              else
                for (final server in servers) _ServerRow(server: server, owned: server.ownerId == user?.id),
              const SizedBox(height: 24),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton(onPressed: () => add(join: false), child: const Text('Create a server')),
                  OutlinedButton(onPressed: () => add(join: true), child: const Text('Join with a code')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One line: a status dot that reflects the last ping, and a way to ping again.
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
      AsyncData<Ping>(:final value) => (p.positive, 'Server reachable', 'server time ${_clock(value.serverTime)}'),
      AsyncError(:final error) => (p.negative, describeError(error), null),
      _ => (p.muted, 'Checking the server', null),
    };
    return Container(
      height: 48,
      padding: const EdgeInsets.only(left: 16, right: 8),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(kRadiusControl + 4),
        border: Border.all(color: p.hairline),
      ),
      child: Row(
        children: [
          StatusDot(color: dot),
          const SizedBox(width: 12),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    label,
                    key: const Key('server-status'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, color: p.text),
                  ),
                ),
                if (meta != null) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: kMono,
                        fontSize: 12,
                        color: p.muted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          TextButton(
            onPressed: ping.isLoading ? null : () => ref.invalidate(pingProvider),
            child: const Text('Check again'),
          ),
        ],
      ),
    );
  }
}

class _ServerRow extends StatefulWidget {
  const _ServerRow({required this.server, required this.owned});

  final Server server;
  final bool owned;

  @override
  State<_ServerRow> createState() => _ServerRowState();
}

class _ServerRowState extends State<_ServerRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: () => context.go('/servers/${widget.server.id}'),
        child: AnimatedContainer(
          duration: kFast,
          curve: kEase,
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: _hover ? p.raised.withValues(alpha: 0.6) : Colors.transparent,
            borderRadius: BorderRadius.circular(kRadiusControl),
          ),
          child: Row(
            children: [
              Avatar(seed: widget.server.id, label: widget.server.initials, size: 32, square: true),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.server.name,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: p.text),
                ),
              ),
              Text(widget.owned ? 'Owner' : 'Member', style: TextStyle(fontSize: 13, color: p.muted)),
              const SizedBox(width: 8),
              Icon(LucideIcons.chevronRight, size: 16, color: _hover ? p.secondary : p.muted),
            ],
          ),
        ),
      ),
    );
  }
}
