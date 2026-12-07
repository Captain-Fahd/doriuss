import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/brand.dart';
import '../core/theme.dart';
import '../servers/servers_notifier.dart';
import 'dialogs.dart';

/// The far-left column: Home, the user's servers, and "add a server".
class ServerRail extends ConsumerWidget {
  const ServerRail({super.key, required this.selectedServerId});

  /// Null on the home screen.
  final String? selectedServerId;

  static const width = 72.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servers = ref.watch(serversProvider);
    final p = Palette.of(context);

    return ColoredBox(
      color: p.deep,
      child: SizedBox(
        width: width,
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 12),
          children: [
            _RailItem(
              tooltip: 'Home',
              selected: selectedServerId == null,
              onTap: () => context.go('/home'),
              child: const BrandMark(size: 40),
            ),
            Center(
              child: Container(
                width: 24,
                height: 1,
                margin: const EdgeInsets.symmetric(vertical: 8),
                color: p.hairline,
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
                    child: Avatar(seed: server.id, label: server.initials, size: 40, square: true),
                  ),
              ],
              AsyncError() => [
                _RailItem(
                  tooltip: "Couldn't load servers. Retry",
                  selected: false,
                  onTap: () => ref.invalidate(serversProvider),
                  child: _PlainTile(icon: LucideIcons.refreshCw, color: p.negative),
                ),
              ],
              _ => const [
                Padding(
                  padding: EdgeInsets.all(28),
                  child: SizedBox.square(dimension: 16, child: CircularProgressIndicator()),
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
              child: _PlainTile(icon: LucideIcons.plus, color: p.secondary),
            ),
          ],
        ),
      ),
    );
  }
}

/// A rail entry. A short bar in the primary text colour marks the open server;
/// hovering shows a shorter one. Nothing else moves.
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
    final barScale = widget.selected ? 1.0 : (_hover ? 0.34 : 0.0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          // Fixed 24px bar, scaled rather than resized.
          TweenAnimationBuilder<double>(
            tween: Tween(end: barScale),
            duration: kFast,
            curve: kEase,
            builder: (context, v, child) =>
                Transform(alignment: Alignment.center, transform: Matrix4.diagonal3Values(1, v, 1), child: child),
            child: Container(
              width: 4,
              height: 24,
              decoration: BoxDecoration(
                color: p.text,
                borderRadius: const BorderRadius.horizontal(right: Radius.circular(2)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Tooltip(
            message: widget.tooltip,
            preferBelow: false,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setState(() => _hover = true),
              onExit: (_) => setState(() => _hover = false),
              child: GestureDetector(onTap: widget.onTap, child: widget.child),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlainTile extends StatelessWidget {
  const _PlainTile({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: p.raised,
        borderRadius: BorderRadius.circular(kRadiusTile),
        border: Border.all(color: p.hairline),
      ),
      child: Icon(icon, size: 18, color: color),
    );
  }
}
