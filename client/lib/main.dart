import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'auth/auth_notifier.dart';
import 'core/theme.dart';
import 'router.dart';

void main() {
  // Plugins (secure storage) need the binding before runApp, since
  // checkStoredAuth() reads the token immediately.
  WidgetsFlutterBinding.ensureInitialized();
  // Lets release builds subset the Lucide fonts down to the icons actually used.
  LucideIcons.forceCompileTimeTreeShaking();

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
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
