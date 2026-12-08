import 'package:flutter/material.dart';

import 'theme.dart';

/// "doriuss" in the interface face. The logo is the name.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.size = 17, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Text(
      'doriuss',
      style: TextStyle(
        fontFamily: kFont,
        fontWeight: FontWeight.w600,
        fontSize: size,
        height: 1,
        letterSpacing: -0.2,
        color: color ?? Palette.of(context).text,
      ),
    );
  }
}

/// The app's mark: a flat ember squircle with a lowercase "d", like an app icon. Used for Home.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: ShapeDecoration(color: p.accent, shape: continuous(size * 0.28)),
      child: Text(
        'd',
        style: TextStyle(
          fontFamily: kFont,
          fontWeight: FontWeight.w600,
          fontSize: size * 0.55,
          height: 1,
          color: p.onAccent,
        ),
      ),
    );
  }
}

/// A server or person without a picture: initials on their [identityColor].
/// Servers are squircles, like app icons; people are circles.
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.seed, required this.label, this.size = 32, this.square = false});

  /// Usually the id, so the colour survives renames.
  final String seed;
  final String label;
  final double size;
  final bool square;

  @override
  Widget build(BuildContext context) {
    final color = identityColor(seed);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: square
          ? ShapeDecoration(color: color, shape: continuous(size * 0.28))
          : BoxDecoration(color: color, shape: BoxShape.circle),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: kFont,
          fontWeight: FontWeight.w600,
          fontSize: (size * (label.length > 1 ? 0.36 : 0.42)).roundToDouble(),
          height: 1,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// First letter of a name, upper-cased.
String initialOf(String name) => name.isEmpty ? '?' : String.fromCharCode(name.runes.first).toUpperCase();

/// The signature detail: an invite code set as a row of keycaps, one
/// character per key, so it reads out loud without mistakes.
class Keycaps extends StatelessWidget {
  const Keycaps(this.code, {super.key, this.onPass = false});

  final String code;

  /// Drawn on the coloured invite pass rather than on the app's surfaces.
  final bool onPass;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final face = onPass ? Colors.white.withValues(alpha: 0.94) : p.raised;
    final ink = onPass ? const Color(0xFF1C1C1E) : p.text;
    final edge = onPass ? Colors.black.withValues(alpha: 0.18) : p.text.withValues(alpha: 0.12);
    return Semantics(
      label: 'Invite code $code',
      excludeSemantics: true,
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final char in code.split(''))
            Container(
              width: 28,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: face,
                borderRadius: BorderRadius.circular(kRadiusKey),
                border: Border(bottom: BorderSide(color: edge, width: 2)),
              ),
              child: Text(
                char,
                style: TextStyle(fontFamily: kMono, fontWeight: FontWeight.w500, fontSize: 17, color: ink),
              ),
            ),
        ],
      ),
    );
  }
}

/// The invite as a pass, like one in Wallet: the server's own colour, its name,
/// and the code in keycaps. The one rich object in the app.
class InvitePass extends StatelessWidget {
  const InvitePass({
    super.key,
    required this.serverId,
    required this.serverName,
    required this.code,
    this.detail,
    this.codeKey,
  });

  final String serverId;
  final String serverName;
  final String code;

  /// A short line under the server name, e.g. "Text and voice channels".
  final String? detail;
  final Key? codeKey;

  static const width = 360.0;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final base = identityColor(serverId);
    // A tone shift within the server's own colour, lighter at the top, like printed card stock.
    final top = Color.lerp(base, Colors.white, 0.10)!;
    const soft = Color(0xC7FFFFFF);
    return Container(
      width: width,
      decoration: ShapeDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [top, base]),
        shape: continuous(kRadiusCard),
        shadows: [BoxShadow(color: p.shadow, blurRadius: 20, offset: const Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Row(
              children: [
                const Wordmark(size: 15, color: Colors.white),
                const Spacer(),
                Text('Invite', style: _passText(13, soft, FontWeight.w500)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: ShapeDecoration(color: Colors.white.withValues(alpha: 0.18), shape: continuous(12)),
                  child: Text(_initials(serverName), style: _passText(16, Colors.white, FontWeight.w600)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        serverName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _passText(20, Colors.white, FontWeight.w600, -0.2),
                      ),
                      if (detail != null) Text(detail!, style: _passText(13, soft, FontWeight.w400)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(height: 1, color: Colors.white.withValues(alpha: 0.16)),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Code', style: _passText(12, soft, FontWeight.w500)),
                const SizedBox(height: 8),
                Keycaps(code, key: codeKey, onPass: true),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static TextStyle _passText(double size, Color color, FontWeight weight, [double spacing = 0]) =>
      TextStyle(fontFamily: kFont, fontSize: size, height: 1.3, fontWeight: weight, color: color, letterSpacing: spacing);

  static String _initials(String name) {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return words.take(2).map(initialOf).join();
  }
}

/// A sentence-case group header, like iOS section headers, with an optional count and action.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing, this.count, this.countKey});

  final String text;
  final Widget? trailing;
  final int? count;
  final Key? countKey;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final style = Theme.of(context).textTheme.labelSmall;
    return SizedBox(
      height: 32,
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
                if (count != null) ...[
                  const SizedBox(width: 6),
                  Text('$count', key: countKey, style: style?.copyWith(color: p.muted, fontFeatures: kTabular)),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// An iOS inset grouped list: rows on one rounded surface, separated by hairlines
/// that start after the leading content.
class GroupedList extends StatelessWidget {
  const GroupedList({super.key, required this.children, this.header, this.footer, this.inset = 16});

  final List<Widget> children;
  final String? header;
  final String? footer;

  /// Where separators start, measured from the leading edge.
  final double inset;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (header != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(header!, style: theme.textTheme.labelSmall),
          ),
        DecoratedBox(
          decoration: ShapeDecoration(color: p.deep, shape: continuous(kRadiusTile)),
          child: ClipRSuperellipse(
            borderRadius: BorderRadius.circular(kRadiusTile),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) Padding(padding: EdgeInsets.only(left: inset), child: const Divider()),
                  children[i],
                ],
              ],
            ),
          ),
        ),
        if (footer != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(footer!, style: theme.textTheme.bodySmall),
          ),
      ],
    );
  }
}

/// One row in a [GroupedList]: 44 tall, hover tint, optional leading and trailing.
class GroupedRow extends StatefulWidget {
  const GroupedRow({
    super.key,
    required this.title,
    this.leading,
    this.trailing,
    this.onTap,
    this.tinted = false,
    this.height = 44,
  });

  final Widget title;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Action rows ("Create a server") take the tint, as on iOS.
  final bool tinted;
  final double height;

  @override
  State<GroupedRow> createState() => _GroupedRowState();
}

class _GroupedRowState extends State<GroupedRow> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final row = AnimatedContainer(
      duration: kFast,
      curve: kEase,
      height: widget.height,
      color: _hover && widget.onTap != null ? p.text.withValues(alpha: 0.04) : Colors.transparent,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          if (widget.leading != null) ...[widget.leading!, const SizedBox(width: 12)],
          Expanded(
            child: DefaultTextStyle.merge(
              style: TextStyle(fontSize: 15, color: widget.tinted ? p.accentInk : p.text),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              child: widget.title,
            ),
          ),
          ?widget.trailing,
        ],
      ),
    );
    if (widget.onTap == null) return row;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: widget.onTap, child: row),
    );
  }
}

/// A small dot that says something true: online, or the server answers.
class StatusDot extends StatelessWidget {
  const StatusDot({super.key, required this.color, this.size = 8});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}
