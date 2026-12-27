import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const ViaMontanaApp());
}

class ViaMontanaApp extends StatefulWidget {
  const ViaMontanaApp({super.key});

  @override
  State<ViaMontanaApp> createState() => _ViaMontanaAppState();
}

class _ViaMontanaAppState extends State<ViaMontanaApp> {
  ThemeMode _themeMode = ThemeMode.system;

  @override
  Widget build(BuildContext context) {
    final platformDark =
        MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final isDark = _themeMode == ThemeMode.dark ||
        (_themeMode == ThemeMode.system && platformDark);

    return MaterialApp(
      title: 'ViaMontana',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: _themeMode,
      home: HomeScreen(
        isDarkMode: isDark,
        onToggleTheme: () {
          setState(() {
            _themeMode = isDark ? ThemeMode.light : ThemeMode.dark;
          });
        },
      ),
    );
  }
}
