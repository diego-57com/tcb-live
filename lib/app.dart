import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'screens/home_shell.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';

/// Versão apresentada nas Definições. Mantida em sincronia com pubspec.yaml.
const String kAppVersion = '2.0.0-rc.1';

class TcbApp extends StatelessWidget {
  const TcbApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeMode = context.select<AppState, ThemeMode>((a) => a.themeMode);
    return MaterialApp(
      title: 'TCB Live',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      home: const HomeShell(),
    );
  }
}
