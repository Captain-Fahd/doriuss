import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../auth/auth_notifier.dart';
import '../core/error_text.dart';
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

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          Text('Hello, ${user?.displayName ?? 'there'}', style: theme.textTheme.headlineMedium),
          if (user != null) Text('@${user.username} · ${user.email}'),
          const SizedBox(height: 4),
          switch (ping) {
            AsyncData(:final value) => Text('Server says ${value.message} (${value.serverTime})'),
            AsyncError(:final error) =>
              Text('Error: ${describeError(error)}', style: TextStyle(color: theme.colorScheme.error)),
            _ => const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
          },
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.center,
            children: [
              FilledButton.icon(
                icon: const Icon(Icons.add),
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
    );
  }
}
