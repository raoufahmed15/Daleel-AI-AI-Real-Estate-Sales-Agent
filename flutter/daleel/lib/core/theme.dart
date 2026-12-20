import 'package:flutter/material.dart';

const seed = Color(0xFFD6A66B);

ThemeData buildTheme(Brightness b) {
  const background = Color(0xFF0B0908);
  const surface = Color(0xFF171310);
  const foreground = Color(0xFFF3ECE3);
  final scheme = b == Brightness.dark
      ? const ColorScheme.dark(
          primary: seed,
          secondary: seed,
          surface: surface,
          onSurface: foreground,
          error: Color(0xFFE57373),
          onError: Color(0xFF260B0B),
        )
      : ColorScheme.fromSeed(seedColor: seed, brightness: b);

  return ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: scheme,
    scaffoldBackgroundColor: b == Brightness.dark ? background : null,
    appBarTheme: const AppBarTheme(
      backgroundColor: background,
      foregroundColor: foreground,
      centerTitle: true,
    ),
    cardTheme: CardThemeData(
      color: b == Brightness.dark ? surface : null,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
            color: b == Brightness.dark
                ? const Color(0xFF3B3128)
                : Colors.black26),
      ),
      isDense: true,
      filled: b == Brightness.dark,
      fillColor: b == Brightness.dark ? surface : null,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: b == Brightness.dark ? surface : null,
      indicatorColor: seed.withValues(alpha: .18),
    ),
    dividerTheme: DividerThemeData(
      color: b == Brightness.dark ? const Color(0xFF332B25) : null,
    ),
  );
}

Color statusColor(String v) {
  switch (v) {
    case 'won':
    case 'available':
    case 'granted':
    case 'resolved':
    case 'integrated':
      return Colors.green;
    case 'lost':
    case 'sold':
    case 'denied':
    case 'cancelled':
    case 'dismissed':
    case 'high':
      return Colors.red;
    case 'reserved':
    case 'in_review':
    case 'negotiation':
    case 'medium':
    case 'unknown':
      return Colors.orange;
    case 'not_implemented':
    case 'not_configured':
      return Colors.blueGrey;
    default:
      return Colors.teal;
  }
}
