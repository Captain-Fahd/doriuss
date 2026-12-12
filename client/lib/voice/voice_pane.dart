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
    final featured = session.spotlightVideo;
    // Everyone gets a tile (their camera, or their avatar), and each shared screen gets its own.
    final tiles = <_Shown>[
      for (final x in session.participants) _Shown(x, x.camera, isScreen: false),
      for (final x in session.participants)
        if (x.screen != null) _Shown(x, x.screen, isScreen: true),
    ];
    Widget tile(_Shown s, {required Size size}) => _Tile(
      shown: s,
      size: size,
      muted: s.participant.isLocal ? session.muted : s.participant.muted,
      volume: session.volumes[s.participant.id] ?? 1,
      featured: false,
    );

    final Widget stage;
    if (session.participants.isEmpty) {
      stage = Center(
        child: Text(status ?? 'Connecting', style: theme.textTheme.bodyMedium?.copyWith(color: p.secondary)),
      );
    } else if (featured != null) {
      final (who, video, isScreen) = featured;
      final big = _Shown(who, video, isScreen: isScreen);
      final rest = [
        for (final s in tiles)
          if (s.video?.id != video.id) s,
      ];
      stage = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: LayoutBuilder(
                builder: (context, box) => _Tile(
                  key: const Key('voice-spotlight'),
                  shown: big,
                  size: box.biggest,
                  muted: who.isLocal ? session.muted : who.muted,
                  volume: session.volumes[who.id] ?? 1,
                  featured: true,
                ),
              ),
            ),
          ),
          SizedBox(
            height: 112,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              children: [
                for (final s in rest)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: tile(s, size: const Size(176, 100)),
                  ),
              ],
            ),
          ),
        ],
      );
    } else {
      stage = SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.center,
            children: [for (final s in tiles) tile(s, size: const Size(240, 150))],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: stage),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 16,
            children: [
              _RoundButton(
                key: const Key('voice-mute'),
                tooltip: session.muted ? 'Unmute' : 'Mute',
                icon: session.muted ? LucideIcons.micOff : LucideIcons.mic,
                background: session.muted ? p.text : p.fill,
                foreground: session.muted ? p.page : p.text,
                onPressed: notifier.toggleMute,
              ),
              _RoundButton(
                key: const Key('voice-camera'),
                tooltip: session.cameraOn ? 'Turn camera off' : 'Turn camera on',
                icon: session.cameraOn ? LucideIcons.video : LucideIcons.videoOff,
                background: session.cameraOn ? p.text : p.fill,
                foreground: session.cameraOn ? p.page : p.text,
                onPressed: () => _attempt(context, notifier.toggleCamera, "Couldn't turn on your camera."),
              ),
              _RoundButton(
                key: const Key('voice-share'),
                tooltip: session.sharing ? 'Stop sharing' : 'Share your screen',
                icon: session.sharing ? LucideIcons.screenShareOff : LucideIcons.screenShare,
                background: session.sharing ? p.accent : p.fill,
                foreground: session.sharing ? p.onAccent : p.text,
                onPressed: () => _attempt(context, () => _share(context, ref), "Couldn't share your screen."),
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
        Container(
          height: 36,
          margin: const EdgeInsets.only(bottom: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 12,
            children: [
              if (status != null) Text(status, key: const Key('voice-status'), style: theme.textTheme.bodySmall),
              Tooltip(
                message: 'Sound and video are encrypted on your device. The media server only relays them.',
                child: Row(
                  key: const Key('voice-e2ee'),
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    Icon(LucideIcons.lock, size: 12, color: p.muted),
                    Text('End-to-end encrypted', style: theme.textTheme.bodySmall?.copyWith(color: p.muted)),
                  ],
                ),
              ),
              if (featured != null)
                TextButton(
                  key: const Key('voice-show-all'),
                  onPressed: () => notifier.spotlight(VoiceSession.showAll),
                  child: const Text('Show everyone'),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// Shares (or stops). Where computer audio would carry the call back to everyone, asks first.
  Future<void> _share(BuildContext context, WidgetRef ref) async {
    final notifier = ref.read(voiceSessionProvider.notifier);
    var withAudio = true;
    if (!session.sharing && notifier.shareAudioEchoesCall) {
      final choice = await showDialog<bool>(context: context, builder: (_) => const _ShareAudioDialog());
      if (choice == null || !context.mounted) return;
      withAudio = choice;
    }
    await notifier.toggleScreenShare(context, withAudio: withAudio);
  }

  static Future<void> _attempt(BuildContext context, Future<void> Function() action, String failure) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$failure ${describeError(e)}')));
    }
  }
}

/// Linux only: computer audio is everything the speakers play, the call included.
class _ShareAudioDialog extends StatelessWidget {
  const _ShareAudioDialog();

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Share computer audio?'),
    content: const SizedBox(
      width: 360,
      child: Text(
        'On Linux this sends everything your computer plays, including this call, so the others '
        'will hear themselves echo. Good for watching something together with everyone muted; '
        'otherwise share the screen alone.',
      ),
    ),
    actions: [
      TextButton(
        key: const Key('share-with-audio'),
        onPressed: () => Navigator.of(context).pop(true),
        child: const Text('Include audio'),
      ),
      FilledButton(
        key: const Key('share-screen-only'),
        onPressed: () => Navigator.of(context).pop(false),
        child: const Text('Screen only'),
      ),
    ],
  );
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

/// What a tile shows: someone's camera or avatar ([video] null), or a screen they share.
class _Shown {
  const _Shown(this.participant, this.video, {required this.isScreen});

  final VoiceParticipant participant;
  final VoiceVideo? video;
  final bool isScreen;
}

/// One tile: a video, or an avatar ringed while they speak. Tapping a video puts it in the
/// spotlight (or back, when it's there); tapping someone else's avatar, or right-clicking or
/// long-pressing their tile, opens their volume.
class _Tile extends ConsumerWidget {
  const _Tile({
    super.key,
    required this.shown,
    required this.size,
    required this.muted,
    required this.volume,
    required this.featured,
  });

  final _Shown shown;
  final Size size;
  final bool muted;
  final double volume;
  final bool featured;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Palette.of(context);
    final participant = shown.participant;
    final video = shown.video;
    final speaking = participant.speaking && !muted && !shown.isScreen;
    final small = size.height < 120;
    final name = shown.isScreen
        ? (participant.isLocal ? 'Your screen' : "${participant.name}'s screen")
        : (participant.isLocal ? '${participant.name} (you)' : participant.name);
    final shape = continuous(kRadiusCard);

    final label = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (shown.isScreen) ...[
          Icon(LucideIcons.monitor, size: 13, color: video != null ? Colors.white : p.secondary),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: kFont,
              fontSize: small ? 12 : 14,
              fontWeight: FontWeight.w500,
              color: video != null ? Colors.white : p.text,
            ),
          ),
        ),
        if (muted && !shown.isScreen) ...[
          const SizedBox(width: 4),
          Icon(LucideIcons.micOff, key: Key('muted-${participant.id}'), size: 13, color: p.negative),
        ],
        if (!participant.isLocal && volume != 1 && !shown.isScreen) ...[
          const SizedBox(width: 4),
          Icon(volume == 0 ? LucideIcons.volumeX : LucideIcons.volume1, size: 13, color: p.muted),
        ],
        if (participant.undecryptable && !shown.isScreen) ...[
          const SizedBox(width: 4),
          Tooltip(
            message: "Can't decrypt their audio or video. One of you may need to rejoin.",
            child: Icon(LucideIcons.lockOpen, key: Key('undecryptable-${participant.id}'), size: 13, color: p.negative),
          ),
        ],
      ],
    );

    final Widget body;
    if (video != null) {
      body = Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: p.deep),
          ref
              .read(voiceSessionProvider.notifier)
              .renderVideo(video, cover: !shown.isScreen, mirror: participant.isLocal && !shown.isScreen),
          Positioned(
            left: 8,
            bottom: 8,
            right: 8,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: ShapeDecoration(color: Colors.black54, shape: continuous(kRadiusKey)),
                child: label,
              ),
            ),
          ),
        ],
      );
    } else {
      final avatar = small ? 40.0 : 56.0;
      body = ColoredBox(
        color: p.deep,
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
              child: Avatar(seed: participant.id, label: initialOf(participant.name), size: avatar),
            ),
            SizedBox(height: small ? 4 : 8),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: label),
          ],
        ),
      );
    }

    final tile = Container(
      key: shown.isScreen ? Key('voice-screen-${participant.id}') : Key('voice-tile-${participant.id}'),
      width: size.width,
      height: size.height,
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(shape: shape),
      foregroundDecoration: video != null && speaking
          ? ShapeDecoration(shape: continuous(kRadiusCard, BorderSide(color: p.positive, width: 2)))
          : null,
      child: body,
    );

    final notifier = ref.read(voiceSessionProvider.notifier);
    VoidCallback? onTap;
    String? tip;
    if (video != null) {
      onTap = () => notifier.spotlight(featured ? VoiceSession.showAll : video.id);
      tip = featured ? 'Show everyone' : 'Make this big';
    } else if (!participant.isLocal) {
      onTap = () => _showVolume(context);
      tip = 'Volume for ${participant.name}';
    }
    final volumeShortcut = participant.isLocal || shown.isScreen ? null : () => _showVolume(context);
    if (onTap == null && volumeShortcut == null) return tile;
    return Tooltip(
      message: tip ?? '',
      waitDuration: const Duration(milliseconds: 600),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(onTap: onTap, onSecondaryTap: volumeShortcut, onLongPress: volumeShortcut, child: tile),
      ),
    );
  }

  Future<void> _showVolume(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => _VolumeDialog(participant: shown.participant),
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
