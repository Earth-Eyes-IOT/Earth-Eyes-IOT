import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Couleurs de l'application, inspirées de la parcelle : olivier, terre, eau.
class Couleurs {
  /// Vert olive : couleur principale (navigation, boutons).
  static const olive = Color(0xFF2F5D3A);

  /// Fond vert sauge très pâle.
  static const sauge = Color(0xFFF1F5EF);

  /// Brun terre : tout ce qui concerne le sol.
  static const terre = Color(0xFF8A5A2B);

  /// Bleu irrigation : eau, cuve, pompe, pluie.
  static const eau = Color(0xFF2B6CB0);

  /// Air : température et humidité de l'air.
  static const air = Color(0xFF5B7F95);

  /// États.
  static const ok = Color(0xFF2E7D32);
  static const attention = Color(0xFFB7791F);
  static const critique = Color(0xFFB3261E);

  /// Texte principal.
  static const encre = Color(0xFF1E2A22);
}

/// Police Figtree (Google Fonts), téléchargée au premier lancement puis gardée en cache.
/// Désactivée dans les tests, qui n'ont pas accès à Internet.
bool utiliserFigtree = true;

ThemeData themeClair() {
  final schema = ColorScheme.fromSeed(
    seedColor: Couleurs.olive,
    primary: Couleurs.olive,
    surface: Colors.white,
    onSurface: Couleurs.encre,
    error: Couleurs.critique,
  );
  return _theme(schema, fond: Couleurs.sauge, bordure: const Color(0xFFDDE5D9));
}

ThemeData themeSombre() {
  final schema = ColorScheme.fromSeed(
    seedColor: Couleurs.olive,
    brightness: Brightness.dark,
  );
  return _theme(schema, fond: schema.surface, bordure: schema.outlineVariant);
}

ThemeData _theme(ColorScheme schema, {required Color fond, required Color bordure}) {
  final base = ThemeData(colorScheme: schema, useMaterial3: true);
  final texte = utiliserFigtree ? GoogleFonts.getTextTheme('Figtree', base.textTheme) : base.textTheme;
  return base.copyWith(
    scaffoldBackgroundColor: fond,
    textTheme: texte.copyWith(
      headlineSmall: texte.headlineSmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3),
      titleLarge: texte.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: texte.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: fond,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: texte.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: schema.onSurface),
    ),
    cardTheme: CardThemeData(
      color: schema.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: bordure),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: schema.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: schema.primaryContainer,
      labelTextStyle: WidgetStatePropertyAll(texte.labelMedium?.copyWith(fontWeight: FontWeight.w600)),
    ),
    chipTheme: base.chipTheme.copyWith(
      side: BorderSide(color: bordure),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: texte.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    dividerTheme: DividerThemeData(color: bordure, space: 1),
  );
}
