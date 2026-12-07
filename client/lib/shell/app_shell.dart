import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../channels/channel_view.dart';
import '../core/brand.dart';
import '../core/theme.dart';
import '../home/home_screen.dart';
import '../servers/servers_notifier.dart';
import 'channel_sidebar.dart';
import 'member_list.dart';
import 'server_rail.dart';

/// The signed-in layout: server rail | channel sidebar | main pane | members.
///
/// Wide windows show every column. Below [_compactWidth] the rail and sidebar
/// move into a drawer; below [_membersWidth] the member list is hidden.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, this.serverId, this.channelId});

  /// Null on the home screen.
  final String? serverId;
  final String? channelId;

  static const _compactWidth = 700.0;
  static const _membersWidth = 1100.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final serverId = this.serverId;
    final sidebar = serverId == null ? const HomeSidebar() : ChannelSidebar(serverId: serverId, channelId: channelId);
    final main = serverId == null ? const HomePane() : ServerPane(serverId: serverId, channelId: channelId);
    final navigation = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ServerRail(selectedServerId: serverId),
        Padding(padding: const EdgeInsets.fromLTRB(0, kGutter, kGutter, kGutter), child: sidebar),
      ],
    );
    final p = Palette.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < _compactWidth) {
          final title = serverId == null ? 'Doriuss' : ref.watch(serverProvider(serverId))?.name ?? '';
          return Scaffold(
            appBar: AppBar(title: Text(title)),
            drawer: Drawer(
              width: ServerRail.width + ChannelSidebar.width + kGutter,
              shape: const RoundedRectangleBorder(),
              child: SafeArea(child: navigation),
            ),
            body: Padding(
              padding: const EdgeInsets.fromLTRB(kGutter, 0, kGutter, kGutter),
              child: Panel(color: p.stage, child: main),
            ),
          );
        }
        // Rail on the bare canvas; sidebar, stage and members float as panels.
        return Scaffold(
          body: SafeArea(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                navigation,
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: kGutter),
                    child: Panel(color: p.stage, child: main),
                  ),
                ),
                if (serverId != null && constraints.maxWidth >= _membersWidth)
                  Padding(
                    padding: const EdgeInsets.all(kGutter),
                    child: MemberList(serverId: serverId),
                  )
                else
                  const SizedBox(width: kGutter),
              ],
            ),
          ),
        );
      },
    );
  }
}
