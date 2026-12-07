import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'theme.dart';

/// "doriuss" in the interface face. The logo is the name.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.size = 16});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Text(
      'doriuss',
      style: TextStyle(
        fontFamily: kFont,
        fontWeight: FontWeight.w600,
        fontSize: size,
        height: 1,
        color: Palette.of(context).text,
      ),
    );
  }
}

/// The app's mark: a flat ember tile with a lowercase "d". Used for Home.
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
      decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(size / 4)),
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
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.seed, required this.label, this.size = 32, this.square = false});

  /// Usually the id, so the colour survives renames.
  final String seed;
  final String label;
  final double size;

  /// Servers are rounded squares; people are circles.
  final bool square;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: identityColor(seed),
        shape: square ? BoxShape.rectangle : BoxShape.circle,
        borderRadius: square ? BorderRadius.circular(size / 4) : null,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: kFont,
          fontWeight: FontWeight.w500,
          fontSize: (size * (label.length > 1 ? 0.36 : 0.44)).roundToDouble(),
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
/// character per key, so it reads and copies out loud without mistakes.
class Keycaps extends StatelessWidget {
  const Keycaps(this.code, {super.key, this.onPaper = false});

  final String code;

  /// Drawn on the invite card's paper rather than on the app's surfaces.
  final bool onPaper;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final face = onPaper ? const Color(0xFFFBF6EA) : p.raised;
    final ink = onPaper ? p.paperInk : p.text;
    final edge = onPaper ? p.paperInk.withValues(alpha: 0.16) : p.hairline;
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
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: face,
                borderRadius: BorderRadius.circular(4),
                border: Border(
                  top: BorderSide(color: edge),
                  left: BorderSide(color: edge),
                  right: BorderSide(color: edge),
                  bottom: BorderSide(color: edge, width: 2),
                ),
              ),
              child: Text(
                char,
                style: TextStyle(fontFamily: kMono, fontWeight: FontWeight.w500, fontSize: 16, color: ink),
              ),
            ),
        ],
      ),
    );
  }
}

/// The invite, drawn as the paper card a friend hands you: the server, its
/// code in keycaps, and an ember postmark. The one rich object in the app.
class InviteCard extends StatelessWidget {
  const InviteCard({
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
    return Container(
      width: width,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: p.paper,
        borderRadius: BorderRadius.circular(kRadiusCard),
        boxShadow: [
          BoxShadow(color: p.shadow, blurRadius: 32, offset: const Offset(0, 12)),
          BoxShadow(color: p.shadow.withValues(alpha: 0.2), blurRadius: 2, offset: const Offset(0, 1)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Invite',
                style: TextStyle(fontFamily: kFont, fontWeight: FontWeight.w500, fontSize: 13, color: p.paperMuted),
              ),
              const Spacer(),
              const _Postmark(),
            ],
          ),
          Row(
            children: [
              Avatar(seed: serverId, label: _initials(serverName), size: 40, square: true),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      serverName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: kFont,
                        fontWeight: FontWeight.w500,
                        fontSize: 20,
                        height: 1.2,
                        color: p.paperInk,
                      ),
                    ),
                    if (detail != null)
                      Text(
                        detail!,
                        style: TextStyle(fontFamily: kFont, fontSize: 13, height: 1.5, color: p.paperMuted),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          // Perforation between the card and its "stub".
          LayoutBuilder(
            builder: (context, c) => Row(
              children: [
                for (var i = 0; i < c.maxWidth ~/ 8; i++)
                  Container(
                    width: 4,
                    height: 1,
                    margin: const EdgeInsets.only(right: 4),
                    color: p.paperInk.withValues(alpha: 0.2),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Keycaps(code, key: codeKey, onPaper: true),
        ],
      ),
    );
  }

  static String _initials(String name) {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return words.take(2).map(initialOf).join();
  }
}

/// A round ink stamp, the only place the accent sits on the card.
class _Postmark extends StatelessWidget {
  const _Postmark();

  @override
  Widget build(BuildContext context) {
    final ink = Palette.of(context).accent;
    return Transform.rotate(
      angle: -0.2,
      child: Container(
        width: 56,
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: ink, width: 1.5),
        ),
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: ink.withValues(alpha: 0.6)),
          ),
          child: Icon(LucideIcons.radio, size: 20, color: ink),
        ),
      ),
    );
  }
}

/// A sentence-case label over a group, with an optional action on the right.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing, this.count, this.countKey});

  final String text;
  final Widget? trailing;
  final int? count;
  final Key? countKey;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SizedBox(
      height: 32,
      child: Row(
        children: [
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
          if (count != null) ...[
            const SizedBox(width: 8),
            Text(
              '$count',
              key: countKey,
              style: TextStyle(
                fontFamily: kMono,
                fontSize: 12,
                color: p.muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }
}

/// A small dot that says something true: green when the server answers.
class StatusDot extends StatelessWidget {
  const StatusDot({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 8,
    height: 8,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}
