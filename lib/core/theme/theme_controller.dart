import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persisted app-wide Light / Dark theme controller.
class ThemeController extends ValueNotifier<ThemeMode> {
  ThemeController._() : super(ThemeMode.light);

  static final ThemeController instance = ThemeController._();

  static const String _prefKey = 'servicelink_theme_mode';

  bool get isDark => value == ThemeMode.dark;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      if (saved == 'dark') {
        value = ThemeMode.dark;
      } else {
        value = ThemeMode.light;
      }
    } catch (_) {
      value = ThemeMode.light;
    }
  }

  Future<void> setDarkMode(bool enabled) async {
    value = enabled ? ThemeMode.dark : ThemeMode.light;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, enabled ? 'dark' : 'light');
    } catch (_) {}
  }

  Future<void> toggle() => setDarkMode(!isDark);
}

/// Reusable 1-tap Light / Dark mode toggle button for AppBars.
class DarkModeToggleButton extends StatelessWidget {
  final Color? color;

  const DarkModeToggleButton({super.key, this.color});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeController.instance,
      builder: (context, mode, _) {
        final isDark = mode == ThemeMode.dark;
        return IconButton(
          tooltip: isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
          icon: Icon(
            isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
            color: color ?? Colors.white,
          ),
          onPressed: () => ThemeController.instance.toggle(),
        );
      },
    );
  }
}
