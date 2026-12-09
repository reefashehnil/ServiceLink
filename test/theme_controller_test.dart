import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:servicelink/core/theme/theme_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ThemeController', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('defaults to light mode and persists dark mode toggle', () async {
      final controller = ThemeController.instance;
      await controller.load();
      expect(controller.value, ThemeMode.light);
      expect(controller.isDark, isFalse);

      await controller.toggle();
      expect(controller.value, ThemeMode.dark);
      expect(controller.isDark, isTrue);

      // Re-loading from SharedPreferences should restore dark mode
      await controller.setDarkMode(true);
      await controller.load();
      expect(controller.value, ThemeMode.dark);

      await controller.setDarkMode(false);
      await controller.load();
      expect(controller.value, ThemeMode.light);
    });
  });
}
