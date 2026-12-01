import 'package:flutter/material.dart';
import 'core/theme/app_theme.dart';
import 'screens/login_screen.dart';

void main() {
  runApp(const SandarApp());
}

class SandarApp extends StatelessWidget {
  const SandarApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SANDAR - Sistem Anteran Nyemil Untidar',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const LoginScreen(),
    );
  }
}