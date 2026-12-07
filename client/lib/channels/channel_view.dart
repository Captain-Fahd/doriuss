import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/error_text.dart';
import '../core/theme.dart';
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
        icon: Icons.travel_explore_rounded,
        title: "This server isn't available",
        message: "It may have been deleted, or you're not a member.",
        action: TextButton(onPressed: () => context.go('/home'), child: const Text('Back to home')),
      );
    }

    return switch (ref.watch(channelsProvider(serverId))) {
      AsyncData(:final value) => switch (effectiveChannel(value, channelId)) {
        final Channel channel => ChannelView(channel: channel),
        null => const _Notice(
          icon: Icons.tag_rounded,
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
class ChannelView extends ConsumerWidget {
  const ChannelView({super.key, required this.channel});

  final Channel channel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Palette.of(context);
    final theme = Theme.of(context);
    final isText = channel.type == ChannelType.text;
    final server = ref.watch(serverProvider(channel.serverId));
    final accent = isText ? p.ember : p.tide;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 60,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Row(
              spacing: 10,
              children: [
                if (isText)
                  Text(
                    '#',
                    style: TextStyle(fontFamily: kMonoFont, fontWeight: FontWeight.w600, fontSize: 22, color: accent),
                  )
                else
                  Icon(Icons.graphic_eq_rounded, color: accent),
                Text(
                  channel.name,
                  key: const Key('channel-title'),
                  style: theme.textTheme.titleLarge?.copyWith(fontSize: 19),
                ),
                if (server != null)
                  Flexible(
                    child: Text(
                      '·  ${isText ? 'text' : 'voice'} in ${server.name}',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.muted, fontSize: 13),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const Divider(),
        Expanded(
          child: isText
              ? _Notice(
                  hero: _ChannelHero(seed: channel.id, glyph: '#', accent: accent),
                  title: 'Welcome to #${channel.name}!',
                  message: "This is the start of the channel. Sending messages isn't available yet.",
                )
              : _Notice(
                  hero: _ChannelHero(seed: channel.id, icon: Icons.graphic_eq_rounded, accent: accent),
                  title: channel.name,
                  message: "Voice chat isn't available yet.",
                ),
        ),
      ],
    );
  }
}

/// The big badge above an empty channel: a soft glow in the channel's accent.
class _ChannelHero extends StatelessWidget {
  const _ChannelHero({required this.seed, required this.accent, this.glyph, this.icon});

  final String seed;
  final Color accent;
  final String? glyph;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      width: 88,
      height: 88,
      decoration: BoxDecoration(
        color: p.raised,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: accent.withValues(alpha: 0.45), width: 1.5),
        boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.28), blurRadius: 40, spreadRadius: 2)],
      ),
      alignment: Alignment.center,
      child: glyph != null
          ? Text(
              glyph!,
              style: TextStyle(
                fontFamily: kMonoFont,
                fontWeight: FontWeight.w600,
                fontSize: 44,
                color: accent,
                height: 1,
              ),
            )
          : Icon(icon, size: 42, color: accent),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({this.icon, this.hero, required this.title, this.message, this.action});

  final IconData? icon;
  final Widget? hero;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              hero ?? Icon(icon, size: 48, color: p.muted),
              const SizedBox(height: 8),
              Text(title, style: theme.textTheme.headlineMedium, textAlign: TextAlign.center),
              if (message != null)
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.muted, height: 1.5),
                ),
              ?action,
            ],
          ),
        ),
      ),
    );
  }
}
