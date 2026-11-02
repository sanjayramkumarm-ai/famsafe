import 'screens/lock/app_lock_gate.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/register_screen.dart';
import 'screens/main_shell.dart';
import 'screens/sos/sos_screen.dart';
import 'providers/auth_provider.dart';

class FamSafeApp extends StatelessWidget {
  const FamSafeApp({super.key});

  ThemeData _blackTheme() {
    final base = ColorScheme.fromSeed(seedColor: const Color(0xFF7C4DFF), brightness: Brightness.dark);
    final scheme = base.copyWith(
      surface: Colors.black,
      surfaceContainerLowest: Colors.black,
      surfaceContainerLow: const Color(0xFF0E0E14),
      surfaceContainer: const Color(0xFF14141C),
      surfaceContainerHigh: const Color(0xFF1A1A24),
      surfaceContainerHighest: const Color(0xFF20202C),
      secondary: const Color(0xFF26A69A),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.black,
      canvasColor: Colors.black,
      appBarTheme: const AppBarTheme(backgroundColor: Colors.black, surfaceTintColor: Colors.transparent),
      navigationBarTheme: const NavigationBarThemeData(backgroundColor: Colors.black, surfaceTintColor: Colors.transparent),
      cardTheme: CardThemeData(
        color: const Color(0xFF14141C),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dialogTheme: const DialogThemeData(backgroundColor: Color(0xFF14141C)),
      bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Color(0xFF14141C)),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      child: const LoginScreen(),
      builder: (context, auth, splash) => MaterialApp(
        title: 'FamSafe',
        builder: (context, child) => AppLockGate(child: child ?? const SizedBox.shrink()),
        theme: _blackTheme(),
        darkTheme: _blackTheme(),
        themeMode: ThemeMode.dark,
        home: auth.isBootstrapping
            ? const Scaffold(body: Center(child: CircularProgressIndicator()))
            : auth.user == null
                ? splash
                : const MainShell(),
        routes: {
          '/login': (_) => const LoginScreen(),
          '/register': (_) => const RegisterScreen(),
          '/sos': (_) => const SosScreen(),
        },
      ),
    );
  }
}