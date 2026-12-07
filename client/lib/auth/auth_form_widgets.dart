import 'package:flutter/material.dart';

import '../core/brand.dart';
import '../core/theme.dart';

/// Login/register layout: what Doriuss is, with an invite card, beside the
/// form on wide windows; just the wordmark above the form on narrow ones.
class AuthFormShell extends StatelessWidget {
  const AuthFormShell({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final form = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 32),
          child,
        ],
      ),
    );

    return Scaffold(
      backgroundColor: p.page,
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 960) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
              child: Center(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [const Wordmark(size: 18), const SizedBox(height: 40), form],
                ),
              ),
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Expanded(child: _Story()),
              VerticalDivider(width: 1, thickness: 1, color: p.hairline),
              Expanded(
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

/// The left half: what the app is for, and the thing a friend sends you to get in.
class _Story extends StatelessWidget {
  const _Story();

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final theme = Theme.of(context);
    return ColoredBox(
      color: p.deep,
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Wordmark(size: 18),
            const Spacer(),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Text and voice channels for your group, on a server one of you runs',
                    style: theme.textTheme.displaySmall,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Got an invite code from a friend? Create an account, then join with it.',
                    style: theme.textTheme.bodyLarge?.copyWith(color: p.secondary, fontSize: 18, height: 28 / 18),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 48),
            Padding(
              padding: const EdgeInsets.only(left: 16),
              child: Transform.rotate(
                angle: -0.04,
                child: const InviteCard(
                  serverId: 'thursday-board-games',
                  serverName: 'Thursday Board Games',
                  code: 'k7QmR2xa',
                  detail: 'Text and voice channels',
                ),
              ),
            ),
            const Spacer(),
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
    final p = Palette.of(context);
    return Container(
      key: const Key('auth-error'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: p.negative.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(kRadiusControl),
        border: Border.all(color: p.negative.withValues(alpha: 0.24)),
      ),
      child: Text(
        message,
        style: TextStyle(fontSize: 13, height: 20 / 13, color: p.negative),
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
    return FilledButton(
      onPressed: loading ? null : onPressed,
      child: loading ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator()) : Text(label),
    );
  }
}
