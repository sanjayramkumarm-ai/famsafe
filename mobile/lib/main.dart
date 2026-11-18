import 'package:famsafe/core/api_warmup.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'app.dart';
import 'providers/auth_provider.dart';
import 'providers/family_provider.dart';

void main() {
  ApiWarmup.ping();
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()..bootstrap()),
        ChangeNotifierProvider<FamilyProvider>(create: (_) => FamilyProvider()),
      ],
      child: const FamSafeApp(),
    ),
  );
}