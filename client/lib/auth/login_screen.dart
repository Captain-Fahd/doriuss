import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth_form_widgets.dart';
import 'auth_validators.dart';
import 'auth_notifier.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    // read, not watch: we're in a callback, not build().
    ref.read(authProvider.notifier).login(_email.text, _password.text);
  }

  @override
  Widget build(BuildContext context) {
    // watch: rebuild when auth state changes (spinner, errors).
    final state = ref.watch(authProvider);
    final isLoading = state is AuthLoading;

    return AuthFormShell(
      title: 'Log in to doriuss',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (state is AuthError) AuthErrorText(state.message),
            TextFormField(
              key: const Key('login-email'),
              controller: _email,
              decoration: const InputDecoration(labelText: 'Email'),
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              textInputAction: TextInputAction.next,
              validator: (v) => validateRequired(v?.trim(), 'Email'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('login-password'),
              controller: _password,
              decoration: const InputDecoration(labelText: 'Password'),
              obscureText: true,
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) => _submit(),
              validator: (v) => validateRequired(v, 'Password'),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: isLoading
                    ? null
                    : () {
                        ref.read(authProvider.notifier).clearError();
                        context.go('/forgot-password');
                      },
                child: const Text('Forgot password?'),
              ),
            ),
            const SizedBox(height: 8),
            SubmitButton(label: 'Log in', loading: isLoading, onPressed: _submit),
            const SizedBox(height: 8),
            TextButton(
              onPressed: isLoading
                  ? null
                  : () {
                      ref.read(authProvider.notifier).clearError();
                      context.go('/register');
                    },
              child: const Text("Don't have an account? Register"),
            ),
          ],
        ),
      ),
    );
  }
}
