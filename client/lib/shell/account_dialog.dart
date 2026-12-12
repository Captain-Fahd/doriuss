import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../auth/auth_models.dart';
import '../auth/auth_notifier.dart';
import '../auth/auth_validators.dart';
import '../core/brand.dart';
import '../core/error_text.dart';
import '../core/theme.dart';
import '../messages/time_format.dart';
import 'dialogs.dart';

/// This account's signed-in devices. autoDispose: fetched fresh each time the dialog opens.
final deviceSessionsProvider = FutureProvider.autoDispose<List<DeviceSession>>(
  (ref) => ref.watch(authRepositoryProvider).sessions(),
);

/// Password and devices.
Future<void> showAccountDialog(BuildContext context) {
  return showDialog<void>(context: context, builder: (_) => const _AccountDialog());
}

class _AccountDialog extends ConsumerWidget {
  const _AccountDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    return Dialog(
      child: SizedBox(
        width: 480,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 640),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Account', style: text.titleLarge),
                const SizedBox(height: 24),
                const _Devices(),
                const SizedBox(height: 24),
                const Divider(),
                const SizedBox(height: 16),
                const _ChangePassword(),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Devices extends ConsumerStatefulWidget {
  const _Devices();

  @override
  ConsumerState<_Devices> createState() => _DevicesState();
}

class _DevicesState extends ConsumerState<_Devices> {
  String? _error;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _error = null);
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    }
    ref.invalidate(deviceSessionsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final sessions = ref.watch(deviceSessionsProvider);
    final repo = ref.read(authRepositoryProvider);
    final list = sessions.value;
    final others = list?.where((s) => !s.current).length ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel('Signed-in devices', count: list?.length),
        if (list != null)
          for (final s in list)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                key: Key('device-${s.id}'),
                children: [
                  Icon(s.current ? LucideIcons.monitorCheck : LucideIcons.monitor, size: 18, color: p.secondary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(s.deviceName, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, color: p.text)),
                        Text(
                          s.current
                              ? 'This device'
                              : 'Last active ${formatDay(s.lastUsedAt)} ${formatTime(s.lastUsedAt)}${s.lastIp == null ? '' : ' · ${s.lastIp}'}',
                          style: TextStyle(fontSize: 13, color: p.muted),
                        ),
                      ],
                    ),
                  ),
                  if (!s.current)
                    TextButton(onPressed: () => _run(() => repo.signOutDevice(s.id)), child: const Text('Sign out')),
                ],
              ),
            )
        else if (sessions.hasError)
          Text(describeError(sessions.error!), style: TextStyle(fontSize: 13, color: p.negative))
        else
          const Padding(
            padding: EdgeInsets.all(12),
            child: Center(child: SizedBox.square(dimension: 16, child: CircularProgressIndicator())),
          ),
        if (_error != null) Text(_error!, style: TextStyle(fontSize: 13, color: p.negative)),
        if (others > 0) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () async {
                if (await confirm(
                  context,
                  title: 'Sign out everywhere else?',
                  message: 'Every other device has to log in again. This one stays signed in.',
                  action: 'Sign out $others',
                )) {
                  await _run(repo.signOutOtherDevices);
                }
              },
              icon: const Icon(LucideIcons.logOut, size: 16),
              label: const Text('Sign out all other devices'),
            ),
          ),
        ],
      ],
    );
  }
}

class _ChangePassword extends ConsumerStatefulWidget {
  const _ChangePassword();

  @override
  ConsumerState<_ChangePassword> createState() => _ChangePasswordState();
}

class _ChangePasswordState extends ConsumerState<_ChangePassword> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;
  bool _done = false;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
      _done = false;
    });
    try {
      await ref.read(authRepositoryProvider).changePassword(_current.text, _next.text);
      _current.clear();
      _next.clear();
      _confirm.clear();
      _done = true;
      ref.invalidate(deviceSessionsProvider); // the other devices are gone now
    } catch (e) {
      _error = describeError(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          const SectionLabel('Change password'),
          TextFormField(
            key: const Key('current-password'),
            controller: _current,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Current password'),
            validator: (v) => validateRequired(v, 'Current password'),
          ),
          TextFormField(
            key: const Key('new-password'),
            controller: _next,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'New password'),
            validator: validateNewPassword,
          ),
          TextFormField(
            key: const Key('confirm-new-password'),
            controller: _confirm,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Confirm new password'),
            onFieldSubmitted: (_) => _submit(),
            validator: (v) => v == _next.text ? null : 'Passwords do not match',
          ),
          Text(
            'Every other device will be signed out.',
            style: TextStyle(fontSize: 13, color: p.muted),
          ),
          if (_error != null) Text(_error!, style: TextStyle(fontSize: 13, color: p.negative)),
          if (_done) Text('Password changed.', style: TextStyle(fontSize: 13, color: p.positive)),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator())
                  : const Text('Change password'),
            ),
          ),
        ],
      ),
    );
  }
}
