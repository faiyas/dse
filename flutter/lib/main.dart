import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'core/app_theme.dart';
import 'database/database_helper.dart';
import 'providers/navigation_provider.dart';
import 'providers/security_provider.dart';
import 'screens/lock/first_launch_setup_screen.dart';
import 'screens/lock/lock_screen.dart';
import 'screens/shell/desktop_shell.dart';
import 'screens/splash/splash_screen.dart';

import 'providers/academic_year_provider.dart';
import 'providers/actual_data_provider.dart';
import 'providers/comparison_provider.dart';
import 'providers/data_mode_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Filter benign Windows raw keyboard modifier sync artifacts (e.g. Alt / Alt+Tab)
  final originalOnError = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    final msg = details.exceptionAsString();
    if (msg.contains('Attempted to send a key down event') ||
        msg.contains('keys in keysPressed')) {
      return;
    }
    if (originalOnError != null) {
      originalOnError(details);
    } else {
      FlutterError.presentError(details);
    }
  };

  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  // Pre-initialize database
  await DatabaseHelper.instance.database;

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => SecurityProvider()..initSecurity(),
        ),
        ChangeNotifierProvider(create: (_) => NavigationProvider()),
        ChangeNotifierProvider(
          create: (_) => AcademicYearProvider()..initAcademicYears(),
        ),
        ChangeNotifierProvider(create: (_) => DataModeProvider()),
        ChangeNotifierProvider(create: (_) => ActualDataProvider()),
        ChangeNotifierProvider(create: (_) => ComparisonProvider()),
      ],
      child: const DSEProcurementApp(),
    ),
  );
}

class DSEProcurementApp extends StatelessWidget {
  const DSEProcurementApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DSE - Directorate of School Education, Puducherry',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const SplashScreen(),
    );
  }
}

class SecurityGatekeeper extends StatelessWidget {
  const SecurityGatekeeper({super.key});

  @override
  Widget build(BuildContext context) {
    final security = Provider.of<SecurityProvider>(context);

    if (security.isLoading) {
      return const Scaffold(
        backgroundColor: AppTheme.primaryDarkNavy,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: Colors.white),
              SizedBox(height: 16),
              Text(
                'Initializing Local SQLite Database & Security Setup...',
                style: TextStyle(color: Colors.white70, fontSize: 14),
              ),
            ],
          ),
        ),
      );
    }

    if (!security.isConfigured) {
      return const FirstLaunchSetupScreen();
    }

    if (security.isLocked) {
      return const LockScreen();
    }

    return const DesktopShell();
  }
}
