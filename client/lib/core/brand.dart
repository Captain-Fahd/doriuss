import 'package:flutter/material.dart';

import 'theme.dart';

/// The Doriuss mark: a lowercase "d" on the ember gradient, with a tide dot
/// for "someone's here". Used as the Home button and on the auth screens.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 48});

  final double size;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            decoration: BoxDecoration(gradient: p.brandGradient, borderRadius: BorderRadius.circular(size * 0.32)),
            alignment: Alignment.center,
            child: Text(
              'd',
              style: TextStyle(
                fontFamily: kDisplayFont,
                fontWeight: FontWeight.w700,
                fontSize: size * 0.62,
                height: 1,
                color: const Color(0xFF1A0D06),
              ),
            ),
          ),
          Positioned(
            right: -size * 0.06,
            top: -size * 0.06,
            child: Container(
              width: size * 0.26,
              height: size * 0.26,
              decoration: BoxDecoration(
                color: p.tide,
                shape: BoxShape.circle,
                border: Border.all(color: p.canvas, width: size * 0.06),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "doriuss." with the full stop in ember.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final style = TextStyle(
      fontFamily: kDisplayFont,
      fontWeight: FontWeight.w700,
      fontSize: size,
      letterSpacing: -size * 0.04,
      color: p.text,
      height: 1,
    );
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: 'doriuss', style: style),
          TextSpan(
            text: '.',
            style: style.copyWith(color: p.ember),
          ),
        ],
      ),
    );
  }
}

/// A server or person, drawn as their initials on their [identityGradient].
class IdentityTile extends StatelessWidget {
  const IdentityTile({super.key, required this.seed, required this.label, this.size = 40, this.circle = false});

  /// Usually an id, so the colours never change when something is renamed.
  final String seed;

  /// Initials or a single letter.
  final String label;
  final double size;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: identityGradient(seed),
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : BorderRadius.circular(size * 0.3),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: kDisplayFont,
          fontWeight: FontWeight.w700,
          fontSize: size * (label.length > 1 ? 0.36 : 0.44),
          letterSpacing: -0.3,
          color: Colors.white,
          shadows: const [Shadow(color: Color(0x40000000), blurRadius: 6, offset: Offset(0, 1))],
        ),
      ),
    );
  }
}

/// First letter of a name, upper-cased, for avatars.
String initialOf(String name) => name.isEmpty ? '?' : String.fromCharCode(name.runes.first).toUpperCase();

/// Text painted with a gradient instead of a flat colour.
class GradientText extends StatelessWidget {
  const GradientText(this.text, {super.key, required this.gradient, this.style});

  final String text;
  final Gradient gradient;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => gradient.createShader(Offset.zero & bounds.size),
      child: Text(text, style: style),
    );
  }
}

/// A floating, rounded surface: the building block of the shell layout.
/// It's a Material so ListTiles inside it can paint their highlight and ink.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.color, this.width});

  final Widget child;
  final Color? color;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Material(
      color: color ?? p.panel,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kPanelRadius),
        side: BorderSide(color: p.line.withValues(alpha: 0.6)),
      ),
      child: SizedBox(width: width, child: child),
    );
  }
}

/// Small mono caption, e.g. section headers: "TEXT CHANNELS".
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontFamily: kMonoFont,
        fontWeight: FontWeight.w600,
        fontSize: 10.5,
        letterSpacing: 1.4,
        color: color ?? Palette.of(context).muted,
      ),
    );
  }
}
