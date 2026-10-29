import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/register_screen.dart';
import 'screens/main_shell.dart';

class FamSafeApp extends StatelessWidget {
  const FamSafeApp({super.key});

ThemeData _theme(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF1A237E), // navy
      brightness: brightness,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: brightness == Brightness.dark
          ? scheme.copyWith(secondary: const Color(0xFF26A69A))
          : ColorScheme.fromSeed(seedColor: const Color(0xFF1A237E))
              .copyWith(secondary: const Color(0xFF00897B)), // teal accent
      cardTheme: CardTheme(
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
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
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        home: auth.isBootstrapping
            ? const Scaffold(body: Center(child: CircularProgressIndicator()))
            : auth.user == null
                ? splash
                : const MainShell(),
        routes: {
          '/login': (_) => const LoginScreen(),
          '/register': (_) => const RegisterScreen(),
        },
      ),
    );
  }
}
