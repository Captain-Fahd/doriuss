import 'package:flutter/material.dart';

import '../core/brand.dart';
import '../core/theme.dart';

/// Login/register layout: a brand panel beside the form on wide windows,
/// stacked above it on narrow ones.
class AuthFormShell extends StatelessWidget {
  const AuthFormShell({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final form = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 400),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: Theme.of(context).textTheme.headlineLarge),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(gradient: p.brandGradient, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 28),
          child,
        ],
      ),
    );

    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 900;
          if (!wide) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
              child: Center(
                child: Column(
                  children: [
                    const Row(mainAxisSize: MainAxisSize.min, spacing: 12, children: [BrandMark(size: 40), Wordmark()]),
                    const SizedBox(height: 32),
                    form,
                  ],
                ),
              ),
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Expanded(
                flex: 5,
                child: Padding(padding: EdgeInsets.all(kGutter), child: _BrandPanel()),
              ),
              Expanded(
                flex: 6,
                child: Center(
                  child: SingleChildScrollView(padding: const EdgeInsets.all(40), child: form),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The left half of the auth screens: mark, wordmark, a line about the app.
class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    Widget bloom(Color c, double size) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: [c.withValues(alpha: 0.42), c.withValues(alpha: 0)]),
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(kPanelRadius + 6),
      child: ColoredBox(
        color: p.panel,
        child: Stack(
          children: [
            Positioned(top: -140, left: -100, child: bloom(p.ember, 520)),
            Positioned(bottom: -200, right: -140, child: bloom(p.tide, 520)),
            Positioned(top: 160, right: 40, child: bloom(p.amber, 220)),
            Padding(
              padding: const EdgeInsets.all(44),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const BrandMark(size: 56),
                  const Spacer(),
                  const Wordmark(size: 64),
                  const SizedBox(height: 18),
                  Text(
                    'Servers, channels and voice,\non hardware you own.',
                    style: TextStyle(
                      fontFamily: kDisplayFont,
                      fontWeight: FontWeight.w500,
                      fontSize: 22,
                      height: 1.35,
                      color: p.text.withValues(alpha: 0.86),
                    ),
                  ),
                  const SizedBox(height: 28),
                  for (final (glyph, line) in const [
                    ('#', 'text channels for every topic'),
                    ('~', 'voice rooms and screen share'),
                    ('*', 'self-hosted, yours to extend'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        spacing: 10,
                        children: [
                          Text(
                            glyph,
                            style: TextStyle(fontFamily: kMonoFont, fontWeight: FontWeight.w600, color: p.ember),
                          ),
                          Text(
                            line,
                            style: TextStyle(fontFamily: kMonoFont, fontSize: 13, color: p.muted),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Inline error banner; shown instead of a SnackBar so it stays put while the
/// user corrects the form.
class AuthErrorText extends StatelessWidget {
  const AuthErrorText(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: const Key('auth-error'),
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: scheme.error.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.error.withValues(alpha: 0.4)),
      ),
      child: Text(
        message,
        style: TextStyle(color: scheme.error, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Submit button that becomes a spinner while [loading].
class SubmitButton extends StatelessWidget {
  const SubmitButton({super.key, required this.label, required this.loading, required this.onPressed});

  final String label;
  final bool loading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 50,
      child: FilledButton(
        onPressed: loading ? null : onPressed,
        child: loading
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : Text(label),
      ),
    );
  }
}
