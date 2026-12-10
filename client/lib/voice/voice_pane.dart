import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../channels/channel_models.dart';
import '../core/brand.dart';
import '../core/error_text.dart';
import '../core/theme.dart';
import '../servers/servers_notifier.dart';
import 'voice_engine.dart';
import 'voice_notifier.dart';

/// Joins [channel]'s call, showing why in a snack bar if it fails.
Future<void> joinVoice(BuildContext context, WidgetRef ref, Channel channel) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await ref.read(voiceSessionProvider.notifier).join(channel);
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text("Couldn't join voice. ${describeError(e)}")));
  }
}

/// The main pane for a voice channel: who's there and a way in, or the call itself.
class VoicePane extends ConsumerWidget {
  const VoicePane({super.key, required this.channel});

  final Channel channel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(voiceSessionProvider);
    if (session != null && session.channel.id == channel.id) return _Call(session: session);
    return _Lobby(channel: channel, inAnotherCall: session != null);
  }
}

class _Lobby extends ConsumerWidget {
  const _Lobby({required this.channel, required this.inAnotherCall});

  final Channel channel;
  final bool inAnotherCall;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Palette.of(context);
    final theme = Theme.of(context);
    final inside = ref.watch(voiceRosterProvider(channel.serverId)).value?[channel.id] ?? const <String>[];
    final names = _names(ref, channel.serverId);
    final who = switch (inside.length) {
      0 => 'No one is here yet',
      1 => '${names[inside.first] ?? 'Someone'} is here',
      _ => '${inside.length} people are here',
    };
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: ShapeDecoration(color: p.fill, shape: continuous(kRadiusCard)),
              child: Icon(LucideIcons.audioLines, size: 24, color: p.secondary),
            ),
            const SizedBox(height: 16),
            Text(channel.name, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              who,
              key: const Key('voice-lobby-who'),
              style: theme.textTheme.bodyMedium?.copyWith(color: p.secondary),
            ),
            if (inside.isNotEmpty) ...[
              const SizedBox(height: 16),
              Wrap(
                spacing: -8,
                children: [
                  for (final id in inside.take(8))
                    DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: p.page, width: 2),
                      ),
                      child: Avatar(seed: id, label: initialOf(names[id] ?? '?'), size: 32),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 24),
            FilledButton.icon(
              key: const Key('voice-join'),
              style: FilledButton.styleFrom(minimumSize: const Size(160, 44)),
              onPressed: () => joinVoice(context, ref, channel),
              icon: const Icon(LucideIcons.phone, size: 16),
              label: Text(inAnotherCall ? 'Switch to this call' : 'Join voice'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Call extends ConsumerWidget {
  const _Call({required this.session});

  final VoiceSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Palette.of(context);
    final theme = Theme.of(context);
    final notifier = ref.read(voiceSessionProvider.notifier);
    final status = switch (session.status) {
      VoiceStatus.connecting => 'Connecting',
      VoiceStatus.reconnecting => 'Reconnecting',
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: session.participants.isEmpty
              ? Center(
                  child: Text(status ?? 'Connecting', style: theme.textTheme.bodyMedium?.copyWith(color: p.secondary)),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      alignment: WrapAlignment.center,
                      children: [
                        for (final participant in session.participants)
                          _ParticipantTile(
                            participant: participant,
                            muted: participant.isLocal ? session.muted : participant.muted,
                            volume: session.volumes[participant.id] ?? 1,
                          ),
                      ],
                    ),
                  ),
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 16,
            children: [
              if (status != null) Text(status, key: const Key('voice-status'), style: theme.textTheme.bodySmall),
              _RoundButton(
                key: const Key('voice-mute'),
                tooltip: session.muted ? 'Unmute' : 'Mute',
                icon: session.muted ? LucideIcons.micOff : LucideIcons.mic,
                background: session.muted ? p.text : p.fill,
                foreground: session.muted ? p.page : p.text,
                onPressed: notifier.toggleMute,
              ),
              _RoundButton(
                key: const Key('voice-leave'),
                tooltip: 'Leave voice',
                icon: LucideIcons.phoneOff,
                background: p.negative,
                foreground: Colors.white,
                onPressed: notifier.leave,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final Color background;
  final Color foreground;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Semantics(
      button: true,
      label: tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onPressed,
          child: AnimatedContainer(
            duration: kFast,
            curve: kEase,
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: background, shape: BoxShape.circle),
            child: Icon(icon, size: 20, color: foreground),
          ),
        ),
      ),
    ),
  );
}

/// One person in the call: their avatar, ringed while they speak. Others' tiles open a volume control.
class _ParticipantTile extends ConsumerWidget {
  const _ParticipantTile({required this.participant, required this.muted, required this.volume});

  final VoiceParticipant participant;
  final bool muted;
  final double volume;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Palette.of(context);
    final theme = Theme.of(context);
    final speaking = participant.speaking && !muted;
    final tile = Container(
      key: Key('voice-tile-${participant.id}'),
      width: 168,
      height: 136,
      decoration: ShapeDecoration(color: p.deep, shape: continuous(kRadiusCard)),
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedContainer(
            key: speaking ? Key('speaking-${participant.id}') : null,
            duration: kFast,
            curve: kEase,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: speaking ? p.positive : Colors.transparent, width: 2),
            ),
            child: Avatar(seed: participant.id, label: initialOf(participant.name), size: 56),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  participant.isLocal ? '${participant.name} (you)' : participant.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                ),
              ),
              if (muted) ...[
                const SizedBox(width: 4),
                Icon(LucideIcons.micOff, key: Key('muted-${participant.id}'), size: 14, color: p.negative),
              ],
              if (!participant.isLocal && volume != 1) ...[
                const SizedBox(width: 4),
                Icon(volume == 0 ? LucideIcons.volumeX : LucideIcons.volume1, size: 14, color: p.muted),
              ],
            ],
          ),
        ],
      ),
    );
    if (participant.isLocal) return tile;
    return Tooltip(
      message: 'Volume for ${participant.name}',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(onTap: () => _showVolume(context, ref), child: tile),
      ),
    );
  }

  Future<void> _showVolume(BuildContext context, WidgetRef ref) => showDialog<void>(
    context: context,
    builder: (context) => _VolumeDialog(participant: participant),
  );
}

class _VolumeDialog extends ConsumerWidget {
  const _VolumeDialog({required this.participant});

  final VoiceParticipant participant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final volume = ref.watch(voiceSessionProvider.select((s) => s?.volumes[participant.id] ?? 1.0));
    final p = Palette.of(context);
    return AlertDialog(
      title: Text(participant.name),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'How loud they are for you. Nobody else hears the change.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(LucideIcons.volumeX, size: 16, color: p.muted),
                Expanded(
                  child: Slider(
                    key: const Key('volume-slider'),
                    value: volume,
                    max: 2,
                    divisions: 20,
                    label: '${(volume * 100).round()}%',
                    onChanged: (v) => ref.read(voiceSessionProvider.notifier).setVolume(participant.id, v),
                  ),
                ),
                SizedBox(
                  width: 48,
                  child: Text(
                    '${(volume * 100).round()}%',
                    textAlign: TextAlign.right,
                    style: TextStyle(fontSize: 13, color: p.secondary, fontFeatures: kTabular),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => ref.read(voiceSessionProvider.notifier).setVolume(participant.id, 1),
          child: const Text('Reset'),
        ),
        FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done')),
      ],
    );
  }
}

/// The people in a voice channel, listed under it in the sidebar.
class VoiceRosterRows extends ConsumerWidget {
  const VoiceRosterRows({super.key, required this.channel});

  final Channel channel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inside = ref.watch(voiceRosterProvider(channel.serverId)).value?[channel.id];
    if (inside == null || inside.isEmpty) return const SizedBox.shrink();
    final p = Palette.of(context);
    final names = _names(ref, channel.serverId);
    // Speaking rings only exist for the call we're in.
    final session = ref.watch(voiceSessionProvider);
    final live = session?.channel.id == channel.id ? {for (final x in session!.participants) x.id: x} : const {};
    return Padding(
      padding: const EdgeInsets.only(left: 32, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final id in inside)
            SizedBox(
              key: Key('voice-roster-${channel.id}-$id'),
              height: 28,
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(1),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: (live[id]?.speaking ?? false) ? p.positive : Colors.transparent,
                        width: 1.5,
                      ),
                    ),
                    child: Avatar(seed: id, label: initialOf(names[id] ?? '?'), size: 20),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      names[id] ?? 'Someone',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: p.secondary),
                    ),
                  ),
                  if (live[id]?.muted ?? false) Icon(LucideIcons.micOff, size: 12, color: p.muted),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Above the user panel while in a call: where you are, mute, and leave. Shown on every screen.
class VoiceBar extends ConsumerWidget {
  const VoiceBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(voiceSessionProvider);
    if (session == null) return const SizedBox.shrink();
    final p = Palette.of(context);
    final channel = session.channel;
    final serverName = ref.watch(serverProvider(channel.serverId))?.name ?? '';
    final notifier = ref.read(voiceSessionProvider.notifier);
    final (label, color) = switch (session.status) {
      VoiceStatus.connected => ('Voice connected', p.positive),
      VoiceStatus.reconnecting => ('Reconnecting', p.accentInk),
      _ => ('Connecting', p.muted),
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        Padding(
          key: const Key('voice-bar'),
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => context.go('/servers/${channel.serverId}/channels/${channel.id}'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            StatusDot(color: color, size: 6),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          '${channel.name} · $serverName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: p.muted),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: session.muted ? 'Unmute' : 'Mute',
                icon: Icon(
                  session.muted ? LucideIcons.micOff : LucideIcons.mic,
                  color: session.muted ? p.negative : null,
                ),
                onPressed: notifier.toggleMute,
              ),
              IconButton(tooltip: 'Leave voice', icon: const Icon(LucideIcons.phoneOff), onPressed: notifier.leave),
            ],
          ),
        ),
      ],
    );
  }
}

/// User id → display name, from the member list (empty while it loads).
Map<String, String> _names(WidgetRef ref, String serverId) => {
  for (final m in ref.watch(membersProvider(serverId)).value ?? const []) m.userId: m.displayName,
};
