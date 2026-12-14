import 'package:flutter/material.dart';

/// Colours taken from the Government Communication Service logo.
class BrandColors {
  /// The logo's main blue: buttons, links and selected items. Readable with
  /// white text.
  static const Color primary = Color(0xFF0672BA);

  /// A deeper shade of the main blue.
  static const Color dark = Color(0xFF044B7C);

  /// The logo's light cyan, for decoration only (too pale for text).
  static const Color accent = Color(0xFF06C6EA);

  /// Pale blue fill and its border.
  static const Color light = Color(0xFFE6F4FB);
  static const Color border = Color(0xFFB5DDF2);

  static ThemeData get theme => ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: primary).copyWith(
          primary: primary,
          onPrimary: Colors.white,
          secondary: accent,
          surface: Colors.white,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ButtonStyle(
            // Darkens the button, which shows on blue and on white alike.
            overlayColor: _overlay(Colors.black, hover: 0.14, press: 0.24),
            elevation: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.disabled)) return 0;
              if (states.contains(WidgetState.pressed)) return 1;
              return states.contains(WidgetState.hovered) ? 6 : 1;
            }),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: ButtonStyle(overlayColor: _overlay(primary, hover: 0.10, press: 0.20)),
        ),
        textButtonTheme: TextButtonThemeData(
          style: ButtonStyle(overlayColor: _overlay(primary, hover: 0.10, press: 0.20)),
        ),
        inputDecorationTheme: InputDecorationTheme(
          errorBorder: _errorBorder(1),
          focusedErrorBorder: _errorBorder(2),
        ),
      );

  static WidgetStateProperty<Color?> _overlay(Color color,
          {required double hover, required double press}) =>
      WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.pressed)) return color.withValues(alpha: press);
        if (states.contains(WidgetState.hovered) || states.contains(WidgetState.focused)) {
          return color.withValues(alpha: hover);
        }
        return null;
      });

  static OutlineInputBorder _errorBorder(double width) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: Colors.red.shade700, width: width),
      );
}
