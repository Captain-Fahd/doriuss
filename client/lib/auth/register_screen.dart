import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'auth_form_widgets.dart';
import 'auth_validators.dart';
import 'auth_view_model.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _displayName = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    for (final c in [_username, _displayName, _email, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    context.read<AuthViewModel>().register(
          username: _username.text,
          email: _email.text,
          password: _password.text,
          displayName: _displayName.text,
        );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthViewModel>();
    final state = auth.state;
    final serverErrors = state is AuthError ? state.fieldErrors : const <String, String>{};

    return AuthFormShell(
      title: 'Create an account',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (state is AuthError) AuthErrorText(state.message),
            TextFormField(
              key: const Key('register-username'),
              controller: _username,
              decoration: InputDecoration(
                labelText: 'Username',
                helperText: "3–32 characters: letters, digits, '_' and '.'",
                errorText: serverErrors.containsKey('username') ? 'Username ${serverErrors['username']}' : null,
              ),
              autofillHints: const [AutofillHints.newUsername],
              textInputAction: TextInputAction.next,
              validator: validateUsername,
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('register-display-name'),
              controller: _displayName,
              decoration: const InputDecoration(labelText: 'Display name (optional)'),
              textInputAction: TextInputAction.next,
              validator: (v) => (v ?? '').trim().length > 64 ? 'At most 64 characters' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('register-email'),
              controller: _email,
              decoration: InputDecoration(
                labelText: 'Email',
                errorText: serverErrors.containsKey('email') ? 'Email ${serverErrors['email']}' : null,
              ),
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              textInputAction: TextInputAction.next,
              validator: validateEmail,
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('register-password'),
              controller: _password,
              decoration: const InputDecoration(labelText: 'Password', helperText: 'At least 8 characters'),
              obscureText: true,
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.next,
              validator: validateNewPassword,
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('register-confirm'),
              controller: _confirm,
              decoration: const InputDecoration(labelText: 'Confirm password'),
              obscureText: true,
              onFieldSubmitted: (_) => _submit(),
              // Cross-field check: reads the other controller.
              validator: (v) => v != _password.text ? 'Passwords do not match' : null,
            ),
            const SizedBox(height: 24),
            SubmitButton(label: 'Register', loading: auth.isLoading, onPressed: _submit),
            const SizedBox(height: 8),
            TextButton(
              onPressed: auth.isLoading
                  ? null
                  : () {
                      context.read<AuthViewModel>().clearError();
                      context.go('/login');
                    },
              child: const Text('Already have an account? Log in'),
            ),
          ],
        ),
      ),
    );
  }
}
