import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/error_text.dart';
import '../core/theme.dart';
import '../servers/servers_notifier.dart';
import '../messages/message_pane.dart';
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
    if (!servers.hasValue) return const _Loading();

    if (ref.watch(serverProvider(serverId)) == null) {
      return _Notice(
        icon: LucideIcons.searchX,
        title: "This server isn't available",
        message: "It may have been deleted, or you're not a member",
        action: OutlinedButton(onPressed: () => context.go('/home'), child: const Text('Back to home')),
      );
    }

    return switch (ref.watch(channelsProvider(serverId))) {
      AsyncData(:final value) => switch (effectiveChannel(value, channelId)) {
        final Channel channel => ChannelView(channel: channel),
        null => const _Notice(
          icon: LucideIcons.hash,
          title: 'No channels yet',
          message: 'The owner can add one with + in the sidebar',
        ),
      },
      AsyncError(:final error) => _Notice(icon: LucideIcons.circleAlert, title: describeError(error)),
      _ => const _Loading(),
    };
  }
}

/// A channel: its header, then its messages (text) or a placeholder (voice, until Phase 4).
class ChannelView extends ConsumerWidget {
  const ChannelView({super.key, required this.channel});

  final Channel channel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Palette.of(context);
    final theme = Theme.of(context);
    final isText = channel.type == ChannelType.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 56,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                Icon(channelIcon(channel.type), size: 18, color: p.muted),
                const SizedBox(width: 8),
                Text(channel.name, key: const Key('channel-title'), style: theme.textTheme.titleMedium),
                const SizedBox(width: 12),
                Container(width: 1, height: 16, color: p.hairline),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    isText ? 'Text channel' : 'Voice channel',
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ),
        const Divider(),
        Expanded(
          child: isText
              ? MessagePane(key: ValueKey(channel.id), channel: channel)
              // Voice arrives in Phase 4; until then the intro sits at the bottom, like an empty page.
              : Align(
                  alignment: Alignment.bottomLeft,
                  child: SingleChildScrollView(child: ChannelIntro(channel: channel, hasMessages: false)),
                ),
        ),
      ],
    );
  }
}

/// The start of a channel: its icon, name and what it is. Sits above the oldest message.
class ChannelIntro extends ConsumerWidget {
  const ChannelIntro({super.key, required this.channel, required this.hasMessages});

  final Channel channel;
  final bool hasMessages;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Palette.of(context);
    final theme = Theme.of(context);
    final isText = channel.type == ChannelType.text;
    final serverName = ref.watch(serverProvider(channel.serverId))?.name ?? '';
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 32, 32, 24),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: p.raised,
                  borderRadius: BorderRadius.circular(kRadiusCard),
                  border: Border.all(color: p.hairline),
                ),
                child: Icon(channelIcon(channel.type), size: 24, color: p.secondary),
              ),
              const SizedBox(height: 16),
              Text(isText ? '#${channel.name}' : channel.name, style: theme.textTheme.headlineMedium),
              const SizedBox(height: 8),
              Text(
                isText
                    ? hasMessages
                        ? 'This is the start of #${channel.name} in $serverName.'
                        : 'This is the start of #${channel.name} in $serverName. Nothing has been said yet.'
                    : "A voice channel in $serverName. Voice chat isn't available yet.",
                style: theme.textTheme.bodyLarge?.copyWith(color: p.secondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) =>
      const Center(child: SizedBox.square(dimension: 16, child: CircularProgressIndicator()));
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
    final p = Palette.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 24, color: p.muted),
              const SizedBox(height: 16),
              Text(title, style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
              if (message != null) ...[
                const SizedBox(height: 8),
                Text(message!, textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
              ],
              if (action != null) ...[const SizedBox(height: 24), action!],
            ],
          ),
        ),
      ),
    );
  }
}
