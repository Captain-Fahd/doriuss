import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../auth/auth_notifier.dart';
import '../core/brand.dart';
import '../core/error_text.dart';
import '../core/theme.dart';
import '../shell/dialogs.dart';
import 'ping_repository.dart';

/// The main pane at /home: a greeting, server health, and ways to get into a server.
class HomePane extends ConsumerWidget {
  const HomePane({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final ping = ref.watch(pingProvider);
    final theme = Theme.of(context);
    final p = Palette.of(context);

    return Stack(
      children: [
        // Two soft colour blooms behind the greeting.
        Positioned(top: -120, right: -80, child: _Bloom(color: p.ember, size: 420)),
        Positioned(bottom: -160, left: -120, child: _Bloom(color: p.tide, size: 380)),
        Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Eyebrow('WELCOME BACK'),
                  const SizedBox(height: 10),
                  GradientText(
                    'Hello, ${user?.displayName ?? 'there'}',
                    gradient: p.brandGradient,
                    style: theme.textTheme.displaySmall?.copyWith(fontSize: 44, height: 1.05),
                  ),
                  if (user != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      '@${user.username} · ${user.email}',
                      style: TextStyle(fontFamily: kMonoFont, fontSize: 13, color: p.muted),
                    ),
                  ],
                  const SizedBox(height: 22),
                  _StatusChip(ping: ping),
                  const SizedBox(height: 28),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      FilledButton.icon(
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Create or join a server'),
                        onPressed: () async {
                          final server = await showAddServerDialog(context);
                          if (server != null && context.mounted) context.go('/servers/${server.id}');
                        },
                      ),
                      OutlinedButton(
                        onPressed: ping.isLoading ? null : () => ref.invalidate(pingProvider),
                        child: const Text('Ping API'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// "● Server says pong (...)" in tide when healthy, danger when not.
class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.ping});

  final AsyncValue<dynamic> ping;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final (color, label) = switch (ping) {
      AsyncData(:final value) => (p.tide, 'Server says ${value.message} (${value.serverTime})'),
      AsyncError(:final error) => (p.danger, 'Error: ${describeError(error)}'),
      _ => (p.muted, 'Checking the server…'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          Flexible(
            child: Text(
              label,
              style: TextStyle(fontFamily: kMonoFont, fontSize: 12, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bloom extends StatelessWidget {
  const _Bloom({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color.withValues(alpha: 0.22), color.withValues(alpha: 0)]),
        ),
      ),
    );
  }
}
