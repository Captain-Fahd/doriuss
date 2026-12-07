import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/brand.dart';
import '../core/theme.dart';
import '../servers/servers_notifier.dart';
import 'dialogs.dart';

/// The far-left column, straight on the window canvas: the Doriuss mark (Home),
/// the user's servers as gradient tiles, and "add a server".
class ServerRail extends ConsumerWidget {
  const ServerRail({super.key, required this.selectedServerId});

  /// Null on the home screen.
  final String? selectedServerId;

  static const width = 76.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servers = ref.watch(serversProvider);
    final p = Palette.of(context);

    return Material(
      type: MaterialType.transparency,
      child: SizedBox(
        width: width,
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 14),
          children: [
            _RailItem(
              tooltip: 'Home',
              selected: selectedServerId == null,
              onTap: () => context.go('/home'),
              child: const BrandMark(size: 46),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 8),
              child: Container(
                height: 2,
                decoration: BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(1)),
              ),
            ),
            ...switch (servers) {
              AsyncData(:final value) => [
                for (final server in value)
                  _RailItem(
                    key: Key('rail-server-${server.id}'),
                    tooltip: server.name,
                    selected: server.id == selectedServerId,
                    onTap: () => context.go('/servers/${server.id}'),
                    child: IdentityTile(seed: server.id, label: server.initials, size: 46),
                  ),
              ],
              AsyncError() => [
                _RailItem(
                  tooltip: "Couldn't load servers. Tap to retry.",
                  selected: false,
                  onTap: () => ref.invalidate(serversProvider),
                  child: _OutlineTile(icon: Icons.refresh, color: p.danger),
                ),
              ],
              _ => [
                Padding(
                  padding: const EdgeInsets.all(26),
                  child: CircularProgressIndicator(strokeWidth: 2, color: p.muted),
                ),
              ],
            },
            _RailItem(
              tooltip: 'Add a server',
              selected: false,
              onTap: () async {
                final server = await showAddServerDialog(context);
                if (server != null && context.mounted) context.go('/servers/${server.id}');
              },
              child: _OutlineTile(icon: Icons.add_rounded, color: p.ember),
            ),
          ],
        ),
      ),
    );
  }
}

/// A rail entry: an ember pill on the left edge marks the open server, and the
/// tile gets a ring. Hovering lifts the tile slightly.
class _RailItem extends StatefulWidget {
  const _RailItem({super.key, required this.tooltip, required this.selected, required this.onTap, required this.child});

  final String tooltip;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_RailItem> createState() => _RailItemState();
}

class _RailItemState extends State<_RailItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final active = widget.selected || _hover;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutBack,
            width: 4,
            height: widget.selected ? 36 : (_hover ? 16 : 0),
            decoration: BoxDecoration(
              gradient: p.brandGradient,
              borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)),
            ),
          ),
          const SizedBox(width: 9),
          Tooltip(
            message: widget.tooltip,
            preferBelow: false,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setState(() => _hover = true),
              onExit: (_) => setState(() => _hover = false),
              child: GestureDetector(
                onTap: widget.onTap,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.all(3),
                  transform: Matrix4.translationValues(0, active && !widget.selected ? -1.5 : 0, 0),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(19),
                    border: Border.all(color: widget.selected ? p.ember : Colors.transparent, width: 2),
                  ),
                  child: widget.child,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OutlineTile extends StatelessWidget {
  const _OutlineTile({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: p.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.line, width: 1.4),
      ),
      child: Icon(icon, color: color),
    );
  }
}
