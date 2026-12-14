import 'package:material_ui/material_ui.dart';

class AppTheme {
  static const _brandGreen = Color(0xFF138A07);
  static const _brandGreenLight = Color(0xFF2EB85C);

  static ThemeData dark() {
    const surface = Color(0xFF1E2127);
    const surfaceContainer = Color(0xFF252A32);
    const surfaceHigh = Color(0xFF2D333D);
    const border = Color(0xFF383F4B);

    final colorScheme = ColorScheme.fromSeed(
      seedColor: _brandGreenLight,
      brightness: Brightness.dark,
      primary: _brandGreenLight,
      surface: surface,
      surfaceContainer: surfaceContainer,
      surfaceContainerHigh: surfaceHigh,
      outlineVariant: border,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: surface,
      dividerColor: border,
      visualDensity: VisualDensity.compact,
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF181B20),
        elevation: 0,
        toolbarHeight: 46,
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 500),
        decoration: BoxDecoration(
          color: const Color(0xFF111317),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: border),
        ),
        textStyle: const TextStyle(color: Colors.white, fontSize: 12),
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: surfaceHigh,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: border),
        ),
      ),
    );
  }

  static ThemeData light() {
    const surface = Color(0xFFF8F9FA);
    const surfaceContainer = Color(0xFFFFFFFF);
    const surfaceHigh = Color(0xFFEDF0F4);
    const border = Color(0xFFD9DFE7);

    final colorScheme = ColorScheme.fromSeed(
      seedColor: _brandGreen,
      brightness: Brightness.light,
      primary: _brandGreen,
      surface: surface,
      surfaceContainer: surfaceContainer,
      surfaceContainerHigh: surfaceHigh,
      outlineVariant: border,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: surface,
      dividerColor: border,
      visualDensity: VisualDensity.compact,
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFFFFFFFF),
        elevation: 0,
        toolbarHeight: 46,
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: surfaceContainer,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: border),
        ),
      ),
    );
  }
}
