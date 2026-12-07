import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'auth/auth_repository.dart';
import 'auth/auth_view_model.dart';
import 'core/api_client.dart';
import 'core/token_storage.dart';
import 'home/home_view_model.dart';
import 'home/ping_repository.dart';
import 'router.dart';

void main() {
  // Plugins (secure storage) need the binding before runApp, since
  // checkStoredAuth() reads the token immediately.
  WidgetsFlutterBinding.ensureInitialized();
  final tokenStorage = SecureTokenStorage();
  final apiClient = ApiClient(tokenStorage: tokenStorage);
  final authRepository = AuthRepository(apiClient: apiClient, tokenStorage: tokenStorage);

  runApp(DoriussApp(
    apiClient: apiClient,
    authViewModel: AuthViewModel(authRepository, unauthorized: apiClient.unauthorized)
      ..checkStoredAuth(),
  ));
}

class DoriussApp extends StatefulWidget {
  const DoriussApp({super.key, required this.apiClient, required this.authViewModel});

  final ApiClient apiClient;
  final AuthViewModel authViewModel;

  @override
  State<DoriussApp> createState() => _DoriussAppState();
}

class _DoriussAppState extends State<DoriussApp> {
  // Built once: rebuilding GoRouter would reset navigation.
  late final GoRouter _router = buildRouter(widget.authViewModel);

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<ApiClient>.value(value: widget.apiClient),
        ChangeNotifierProvider<AuthViewModel>.value(value: widget.authViewModel),
        ChangeNotifierProvider<HomeViewModel>(
          create: (context) => HomeViewModel(PingRepository(context.read<ApiClient>())),
        ),
      ],
      child: MaterialApp.router(
        title: 'Doriuss',
        theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
        darkTheme: ThemeData(
          colorSchemeSeed: Colors.indigo,
          brightness: Brightness.dark,
          useMaterial3: true,
        ),
        routerConfig: _router,
      ),
    );
  }
}
