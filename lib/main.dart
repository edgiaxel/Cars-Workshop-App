import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/router/app_router.dart';
import 'app/theme/app_theme.dart';
import 'config/app_config.dart';
import 'features/notifications/presentation/widgets/realtime_notification_overlay.dart';

/// Application entry point.
/// Initializes Flutter bindings, enables web semantics, connects Supabase, and launches [PitMateApp].
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    // Expose semantic DOM nodes on web for accessibility and browser automation.
    SemanticsBinding.instance.ensureSemantics();
  }

  if (AppConfig.isConfigured) {
    try {
      await Supabase.initialize(
        url: AppConfig.supabaseUrl,
        publishableKey: AppConfig.supabaseAnonKey,
      );
    } catch (e) {
      debugPrint('Supabase initialization deferred: $e');
    }
  }

  runApp(const PitMateApp());
}

/// Root widget for PitMate.
/// Wraps the app in Riverpod [ProviderScope], applies [AppTheme.lightTheme] / [AppTheme.darkTheme],
/// hooks up GoRouter ([appRouter]), and mounts global realtime toast notifications.
class PitMateApp extends StatelessWidget {
  const PitMateApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      child: StreamBuilder<AuthState>(
        stream: Supabase.instance.client.auth.onAuthStateChange,
        builder: (context, snapshot) {
          final session =
              snapshot.data?.session ??
              Supabase.instance.client.auth.currentSession;
          final role = session?.user.userMetadata?['role'] as String?;
          final themeMode = switch (role) {
            'admin' => ThemeMode.dark,
            'customer' => ThemeMode.dark,
            'mechanic' => ThemeMode.dark,
            _ => ThemeMode.system,
          };

          return MaterialApp.router(
            title: AppConfig.appName,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: themeMode,
            routerConfig: appRouter,
            builder: (context, child) => RealtimeNotificationOverlay(
              child: child ?? const SizedBox.shrink(),
            ),
          );
        },
      ),
    );
  }
}
