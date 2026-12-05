import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../auth/auth_view_model.dart';
import 'home_view_model.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    // Ping once when the screen first appears (and only once).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<HomeViewModel>().pingApi();
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthViewModel>().user;
    final home = context.watch<HomeViewModel>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Doriuss'),
        actions: [
          IconButton(
            tooltip: 'Log out',
            icon: const Icon(Icons.logout),
            onPressed: () => context.read<AuthViewModel>().logout(),
          ),
        ],
      ),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            Text('Hello, ${user?.displayName ?? 'there'}',
                style: Theme.of(context).textTheme.headlineMedium),
            if (user != null) Text('@${user.username} · ${user.email}'),
            const SizedBox(height: 12),
            if (home.isLoading)
              const CircularProgressIndicator()
            else if (home.error != null)
              Text('Error: ${home.error}', style: TextStyle(color: Theme.of(context).colorScheme.error))
            else if (home.ping != null)
              Text('Server says ${home.ping!.message} (${home.ping!.serverTime})'),
            OutlinedButton(
              onPressed: home.isLoading ? null : home.pingApi,
              child: const Text('Ping API'),
            ),
          ],
        ),
      ),
    );
  }
}
