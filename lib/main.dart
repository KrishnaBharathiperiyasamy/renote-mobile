import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/config/env_config.dart';
import 'core/network/api_client.dart';
import 'core/theme/app_theme.dart';
import 'core/routing/app_router.dart';
import 'providers/theme_provider.dart';
import 'services/storage_service.dart';
import 'services/app_links_service.dart';

void main() async {
  // 1. Initialize Flutter bindings
  WidgetsFlutterBinding.ensureInitialized();

  // 2. Initialize storage
  final storage = StorageService();
  await storage.init();

  // 3. Load saved backend configuration & 4. Apply to Auth and Data API
  final savedBackendHost = storage.getBackendHost();
  EnvConfig.init(savedHost: savedBackendHost);

  // 5. Initialize API clients and Dio instances
  ApiClient();

  // 6. Initialize authentication and other application services
  final container = ProviderContainer();
  AppLinksService().setProviderContainer(container);
  await AppLinksService().init();

  // 7. Run the Flutter application
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const ReNoteApp(),
    ),
  );
}

class ReNoteApp extends ConsumerWidget {
  const ReNoteApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeProvider);

    return MaterialApp.router(
      title: 'ReNote',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: AppLinksService.scaffoldMessengerKey,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      routerConfig: AppRouter.router,
    );
  }
}
