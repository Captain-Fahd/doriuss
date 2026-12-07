import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth/auth_notifier.dart';
import 'router.dart';

void main() {
  // Plugins (secure storage) need the binding before runApp, since
  // checkStoredAuth() reads the token immediately.
  WidgetsFlutterBinding.ensureInitialized();

  // Repositories already turn failures into readable errors with a Retry
  // button, so don't let Riverpod silently retry failed requests as well.
  final container = ProviderContainer(retry: (_, _) => null);
  container.read(authProvider.notifier).checkStoredAuth();

  runApp(UncontrolledProviderScope(container: container, child: const DoriussApp()));
}

class DoriussApp extends ConsumerWidget {
  const DoriussApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Doriuss',
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      darkTheme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
