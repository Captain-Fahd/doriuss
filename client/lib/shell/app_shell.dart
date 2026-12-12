import '../voice/voice_notifier.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../channels/channel_view.dart';
import '../core/theme.dart';
import '../home/home_screen.dart';
import '../realtime/realtime_providers.dart';
import '../servers/servers_notifier.dart';
import 'channel_sidebar.dart';
import 'member_list.dart';
import 'server_rail.dart';

/// The signed-in layout: server rail | channel sidebar | main pane | members.
///
/// Columns are flush and separated by hairlines: the rail, sidebar and member
/// list sit one step darker than the main pane. Below [_compactWidth] the rail
/// and sidebar move into a drawer; below [_membersWidth] the member list hides.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, this.serverId, this.channelId});

  /// Null on the home screen.
  final String? serverId;
  final String? channelId;

  static const _compactWidth = 720.0;
  static const _membersWidth = 1120.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Keeps server lists, channels and members current while signed in.
    ref.watch(serverLiveUpdatesProvider);
    ref.listen(voiceEndedProvider, (_, reason) {
      if (reason != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(reason)));
    });
    ref.listen(serverRemovalProvider, (_, removal) {
      if (removal == null) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('You were removed from ${removal.serverName}.')));
      if (removal.serverId == this.serverId) GoRouter.of(context).go('/home');
    });
    final serverId = this.serverId;
    final sidebar = serverId == null ? const HomeSidebar() : ChannelSidebar(serverId: serverId, channelId: channelId);
    final main = serverId == null ? const HomePane() : ServerPane(serverId: serverId, channelId: channelId);
    final p = Palette.of(context);
    final rule = VerticalDivider(width: 1, thickness: 1, color: p.hairline);
    final navigation = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ServerRail(selectedServerId: serverId),
        rule,
        sidebar,
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < _compactWidth) {
          final title = serverId == null ? 'Home' : ref.watch(serverProvider(serverId))?.name ?? '';
          return Scaffold(
            appBar: AppBar(title: Text(title)),
            drawer: Drawer(
              width: ServerRail.width + 1 + ChannelSidebar.width,
              shape: const RoundedRectangleBorder(),
              child: SafeArea(child: navigation),
            ),
            body: main,
          );
        }
        return Scaffold(
          body: SafeArea(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                navigation,
                rule,
                Expanded(
                  child: ColoredBox(color: p.page, child: main),
                ),
                if (serverId != null && constraints.maxWidth >= _membersWidth) ...[
                  rule,
                  MemberList(serverId: serverId),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
