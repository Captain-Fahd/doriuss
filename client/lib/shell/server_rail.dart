import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
    final scheme = Theme.of(context).colorScheme;

    return Material(
      color: scheme.surfaceContainerHighest,
      child: SizedBox(
        width: width,
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 12),
          children: [
            _RailButton(
              tooltip: 'Home',
              selected: selectedServerId == null,
              onTap: () => context.go('/home'),
              child: const Icon(Icons.forum),
            ),
            const Padding(padding: EdgeInsets.symmetric(horizontal: 20, vertical: 4), child: Divider()),
            ...switch (servers) {
              AsyncData(:final value) => [
                for (final server in value)
                  _RailButton(
                    key: Key('rail-server-${server.id}'),
                    tooltip: server.name,
                    selected: server.id == selectedServerId,
                    onTap: () => context.go('/servers/${server.id}'),
                    child: Text(server.initials, style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
              ],
              AsyncError() => [
                _RailButton(
                  tooltip: "Couldn't load servers. Tap to retry.",
                  selected: false,
                  onTap: () => ref.invalidate(serversProvider),
                  child: Icon(Icons.refresh, color: scheme.error),
                ),
              ],
              _ => const [
                Padding(
                  padding: EdgeInsets.all(24),
                  child: SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2)),
                ),
              ],
            },
            _RailButton(
              tooltip: 'Add a server',
              selected: false,
              onTap: () async {
                final server = await showAddServerDialog(context);
                if (server != null && context.mounted) context.go('/servers/${server.id}');
              },
              child: Icon(Icons.add, color: scheme.primary),
            ),
          ],
        ),
      ),
    );
  }
}

/// A round icon that turns into a rounded square with a pill marker when selected.
class _RailButton extends StatelessWidget {
  const _RailButton({
    super.key,
    required this.tooltip,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 4,
            height: selected ? 40 : 0,
            decoration: BoxDecoration(
              color: scheme.onSurface,
              borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)),
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: tooltip,
            preferBelow: false,
            child: Material(
              color: selected ? scheme.primary : scheme.surface,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(selected ? 16 : 24)),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: SizedBox.square(
                  dimension: 48,
                  child: Center(
                    child: IconTheme.merge(
                      data: IconThemeData(color: selected ? scheme.onPrimary : null),
                      child: DefaultTextStyle.merge(
                        style: TextStyle(color: selected ? scheme.onPrimary : scheme.onSurface),
                        child: child,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
