import 'screens/lock/app_lock_gate.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/register_screen.dart';
import 'screens/main_shell.dart';
import 'screens/sos/sos_screen.dart';
import 'providers/auth_provider.dart';
import 'providers/theme_provider.dart';

class FamSafeApp extends StatelessWidget {
  const FamSafeApp({super.key});

  ThemeData _blackTheme() {
    final base = ColorScheme.fromSeed(seedColor: const Color(0xFF9E9E9E), brightness: Brightness.dark);
    final scheme = base.copyWith(
      surface: Colors.black,
      surfaceContainerLowest: Colors.black,
      surfaceContainerLow: const Color(0xFF0E0E14),
      surfaceContainer: const Color(0xFF14141C),
      surfaceContainerHigh: const Color(0xFF1A1A24),
      surfaceContainerHighest: const Color(0xFF20202C),
      secondary: const Color(0xFF26A69A), primary: Colors.white, onPrimary: Colors.black, primaryContainer: const Color(0xFF2C2C2C), onPrimaryContainer: Colors.white, secondaryContainer: const Color(0xFF2C2C2C), onSecondaryContainer: Colors.white, surfaceTint: Colors.transparent,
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

  ThemeData _lightTheme() {
    final base = ColorScheme.fromSeed(seedColor: const Color(0xFF9E9E9E), brightness: Brightness.light);
    final scheme = base.copyWith(
      surface: Colors.white,
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFF6F6F6),
      surfaceContainer: const Color(0xFFF0F0F0),
      surfaceContainerHigh: const Color(0xFFEAEAEA),
      surfaceContainerHighest: const Color(0xFFE3E3E3),
      secondary: const Color(0xFF26A69A), primary: Colors.black, onPrimary: Colors.white, primaryContainer: const Color(0xFFE0E0E0), onPrimaryContainer: Colors.black, secondaryContainer: const Color(0xFFE0E0E0), onSecondaryContainer: Colors.black, surfaceTint: Colors.transparent,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.white,
      canvasColor: Colors.white,
      appBarTheme: const AppBarTheme(backgroundColor: Colors.white, surfaceTintColor: Colors.transparent),
      navigationBarTheme: const NavigationBarThemeData(backgroundColor: Colors.white, surfaceTintColor: Colors.transparent),
      cardTheme: CardThemeData(
        color: const Color(0xFFF0F0F0),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dialogTheme: const DialogThemeData(backgroundColor: Colors.white),
      bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Colors.white),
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
    return ChangeNotifierProvider<ThemeProvider>(
      create: (_) => ThemeProvider()..load(),
      child: Consumer2<AuthProvider, ThemeProvider>(
        child: const LoginScreen(),
        builder: (context, auth, theme, splash) => MaterialApp(
          title: 'FamSafe',
          builder: (context, child) => AppLockGate(child: child ?? const SizedBox.shrink()),
          theme: _lightTheme(),
          darkTheme: _blackTheme(),
          themeMode: theme.mode,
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
      ),
    );
  }
}