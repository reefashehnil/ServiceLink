import 'package:flutter/material.dart';

class AppColors {
  // Brand colors matching the ServiceLink logo
  static const Color primary = Color(0xFF1B6B93);      // Deep Ocean Blue
  static const Color primaryDark = Color(0xFF0B3A52);  // Dark Navy Blue for splash & headers
  static const Color secondary = Color(0xFF4FC0D0);    // Vibrant Cyan
  static const Color accent = Color(0xFFA2FF86);       // Fresh Accent

  // Light palette
  static const Color background = Color(0xFFF8FAFC);   // Soft clean background
  static const Color surface = Colors.white;
  static const Color textPrimary = Color(0xFF1E293B);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color textLight = Colors.white;
  static const Color border = Color(0xFFE2E8F0);

  // Dark palette
  static const Color darkBackground = Color(0xFF0B1220);
  static const Color darkSurface = Color(0xFF152033);
  static const Color darkSurfaceAlt = Color(0xFF1E293B);
  static const Color darkBorder = Color(0xFF2A3A52);
  static const Color darkTextPrimary = Color(0xFFF1F5F9);
  static const Color darkTextSecondary = Color(0xFF94A3B8);

  // Functional colors
  static const Color error = Color(0xFFEF4444);
  static const Color success = Color(0xFF10B981);

  // Theme-aware helpers
  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color bg(BuildContext context) =>
      isDark(context) ? darkBackground : background;

  static Color card(BuildContext context) =>
      isDark(context) ? darkSurface : surface;

  static Color inputFill(BuildContext context) =>
      isDark(context) ? darkSurfaceAlt : background;

  static Color borderOf(BuildContext context) =>
      isDark(context) ? darkBorder : border;

  static Color textPrimaryOf(BuildContext context) =>
      isDark(context) ? darkTextPrimary : textPrimary;

  static Color textSecondaryOf(BuildContext context) =>
      isDark(context) ? darkTextSecondary : textSecondary;

  static Color accentTextOf(BuildContext context) =>
      isDark(context) ? secondary : primary;
}
