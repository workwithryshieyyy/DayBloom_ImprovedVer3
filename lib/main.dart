import 'package:flutter/material.dart';
import 'db.dart';
import 'theme.dart';
import 'screens/auth_screen.dart';
import 'screens/home_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final userId = await AppDb.instance.currentUserId();
  if (userId != null) await loadThemeFor(userId);
  runApp(DayBloomApp(userId: userId));
}

class DayBloomApp extends StatelessWidget {
  const DayBloomApp({super.key, this.userId});
  final int? userId;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: themePalette,
      builder: (context, palette, _) => ValueListenableBuilder<ThemeMode>(
      valueListenable: themeMode,
      builder: (context, mode, _) => MaterialApp(
        title: 'DayBloom',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: mode,
        home: userId == null ? const AuthScreen() : HomeShell(userId: userId!),
      ),
    ));
  }
}
