import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/error_text.dart';
import '../servers/servers_notifier.dart';
import '../shell/channel_sidebar.dart';
import 'channel_models.dart';
import 'channels_notifier.dart';

/// The main pane when a server is open: the selected channel, or why there isn't one.
class ServerPane extends ConsumerWidget {
  const ServerPane({super.key, required this.serverId, required this.channelId});

  final String serverId;
  final String? channelId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servers = ref.watch(serversProvider);
    if (!servers.hasValue) return const Center(child: CircularProgressIndicator());

    if (ref.watch(serverProvider(serverId)) == null) {
      return _Notice(
        icon: Icons.search_off,
        title: "This server isn't available",
        message: "It may have been deleted, or you're not a member.",
        action: TextButton(onPressed: () => context.go('/home'), child: const Text('Back to home')),
      );
    }

    return switch (ref.watch(channelsProvider(serverId))) {
      AsyncData(:final value) => switch (effectiveChannel(value, channelId)) {
          final Channel channel => ChannelView(channel: channel),
          null => const _Notice(
              icon: Icons.tag,
              title: 'No channels yet',
              message: 'The owner can add one with + in the sidebar.',
            ),
        },
      AsyncError(:final error) => _Notice(icon: Icons.error_outline, title: describeError(error)),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }
}

/// A channel's header and (for now) an empty-state body. Messages arrive in Phase 3, voice in Phase 4.
class ChannelView extends StatelessWidget {
  const ChannelView({super.key, required this.channel});

  final Channel channel;

  @override
  Widget build(BuildContext context) {
    final isText = channel.type == ChannelType.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 56,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              spacing: 8,
              children: [
                Icon(isText ? Icons.tag : Icons.volume_up),
                Text(channel.name, key: const Key('channel-title'), style: Theme.of(context).textTheme.titleMedium),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: isText
              ? _Notice(
                  icon: Icons.tag,
                  title: 'Welcome to #${channel.name}!',
                  message: "This is the start of the channel. Sending messages isn't available yet.",
                )
              : _Notice(
                  icon: Icons.volume_up,
                  title: channel.name,
                  message: "Voice chat isn't available yet.",
                ),
        ),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.title, this.message, this.action});

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Icon(icon, size: 48, color: theme.colorScheme.outline),
            Text(title, style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
            if (message != null) Text(message!, textAlign: TextAlign.center),
            ?action,
          ],
        ),
      ),
    );
  }
}
