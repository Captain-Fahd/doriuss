import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../channels/channel_view.dart';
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
      children: [
        ServerRail(selectedServerId: serverId),
        sidebar,
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < _compactWidth) {
          final title = serverId == null ? 'Doriuss' : ref.watch(serverProvider(serverId))?.name ?? '';
          return Scaffold(
            appBar: AppBar(title: Text(title)),
            drawer: Drawer(
              width: ServerRail.width + ChannelSidebar.width,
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
                Expanded(child: main),
                if (serverId != null && constraints.maxWidth >= _membersWidth) MemberList(serverId: serverId),
              ],
            ),
          ),
        );
      },
    );
  }
}
