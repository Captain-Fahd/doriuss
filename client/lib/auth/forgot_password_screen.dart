import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/api_exceptions.dart';
import '../core/error_text.dart';
import 'auth_form_widgets.dart';
import 'auth_notifier.dart';
import 'auth_validators.dart';

/// "Forgot password": ask for a code by email, then set a new password with it.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_email, _code, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = ref.read(authRepositoryProvider);
    try {
      if (!_codeSent) {
        await repo.requestPasswordReset(_email.text);
        _codeSent = true;
      } else {
        await repo.resetPassword(_code.text, _password.text);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Password changed. Log in with your new password.')),
        );
        context.go('/login');
        return;
      }
    } on ApiException catch (e) {
      _error = switch (e.statusCode) {
        429 => 'Too many attempts. Wait a while and try again.',
        503 => "This server can't send email, so passwords can't be reset here. Ask whoever runs it.",
        _ => describeError(e),
      };
    } on AppException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return AuthFormShell(
      title: 'Reset your password',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) AuthErrorText(_error!),
            if (!_codeSent) ...[
              Text(
                "Enter your account's email. If it has an account, we'll send it a code.",
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('reset-email'),
                controller: _email,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Email'),
                keyboardType: TextInputType.emailAddress,
                onFieldSubmitted: (_) => _submit(),
                validator: validateEmail,
              ),
            ] else ...[
              Text(
                'If ${_email.text.trim()} has an account, a code is on its way. It works for 30 minutes.',
                key: const Key('reset-sent'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('reset-code'),
                controller: _code,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Code', hintText: 'XXXX-XXXX-XXXX'),
                validator: (v) => validateRequired(v?.trim(), 'Code'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('reset-password'),
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'New password'),
                validator: validateNewPassword,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('reset-confirm'),
                controller: _confirm,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Confirm new password'),
                onFieldSubmitted: (_) => _submit(),
                validator: (v) => v == _password.text ? null : 'Passwords do not match',
              ),
            ],
            const SizedBox(height: 24),
            SubmitButton(label: _codeSent ? 'Set new password' : 'Send code', loading: _busy, onPressed: _submit),
            const SizedBox(height: 8),
            if (_codeSent)
              TextButton(
                onPressed: _busy ? null : () => setState(() => _codeSent = false),
                child: const Text('Send another code'),
              ),
            TextButton(
              onPressed: _busy ? null : () => context.go('/login'),
              child: const Text('Back to log in'),
            ),
          ],
        ),
      ),
    );
  }
}
