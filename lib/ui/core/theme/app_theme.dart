import 'package:material_ui/material_ui.dart';

class AppTheme {
  const AppTheme._();

  // Classic tournament board palette (high contrast for marks & arrows).
  static const Color lightSquare = Color(0xFFEEEED2);
  static const Color darkSquare = Color(0xFF769656);
  static const Color lastMoveLight = Color(0xFFF6F669);
  static const Color lastMoveDark = Color(0xFFBACA2B);
  static const Color selectedSquare = Color(0x88FFEB3B);

  // Dark studio UI palette.
  static const Color scaffoldBg = Color(0xFF16181D);
  static const Color surfaceBg = Color(0xFF1F232B);
  static const Color surfaceElevated = Color(0xFF2A2F3A);
  static const Color accent = Color(0xFF4CAF50);

  static ThemeData darkTheme() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: Brightness.dark,
      surface: surfaceBg,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: scaffoldBg,
      appBarTheme: const AppBarTheme(
        backgroundColor: surfaceBg,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: surfaceBg,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    );
  }
}
