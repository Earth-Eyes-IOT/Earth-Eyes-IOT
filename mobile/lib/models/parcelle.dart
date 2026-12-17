import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';

/// Types de sol proposés (ils changent la vitesse à laquelle le sol sèche).
const typesSol = {
  'argileux': 'Argileux (retient l\'eau)',
  'limoneux': 'Limoneux (équilibré)',
  'sableux': 'Sableux (sèche vite)',
};

/// Cultures proposées. L'utilisateur peut aussi en saisir une autre.
const culturesProposees = ['Blé', 'Orge', 'Maïs', 'Tomate', 'Pomme de terre', 'Olivier', 'Menthe'];

/// Description de la parcelle suivie : ce que représentent les mesures des capteurs.
/// Format de GET / POST /settings/parcel (docs/contrats.md).
class Parcelle {
  final String nom;
  final String? culture;

  /// Surface totale de la parcelle, en m².
  final double? surfaceTotaleM2;

  /// Surface couverte par l'irrigation (la zone suivie par les capteurs), en m².
  final double? surfaceIrrigueeM2;

  final String? typeSol;
  final double? latitude;
  final double? longitude;

  /// Adresse lisible de la position (ex. « Place El Hedim, Témara »), trouvée à partir du GPS.
  final String? adresse;

  const Parcelle({
    this.nom = 'Ma parcelle',
    this.culture,
    this.surfaceTotaleM2,
    this.surfaceIrrigueeM2,
    this.typeSol,
    this.latitude,
    this.longitude,
    this.adresse,
  });

  /// Vrai quand les informations principales sont renseignées.
  bool get estComplete => culture != null && surfaceIrrigueeM2 != null && latitude != null && longitude != null;

  bool get aPosition => latitude != null && longitude != null;

  /// Volume d'eau en litres pour apporter [mm] millimètres sur la surface irriguée (1 mm = 1 L/m²).
  double? litresPour(double mm) => surfaceIrrigueeM2 == null ? null : surfaceIrrigueeM2! * mm;

  Parcelle copier({
    String? nom,
    String? culture,
    double? surfaceTotaleM2,
    double? surfaceIrrigueeM2,
    String? typeSol,
    double? latitude,
    double? longitude,
    String? adresse,
  }) =>
      Parcelle(
        nom: nom ?? this.nom,
        culture: culture ?? this.culture,
        surfaceTotaleM2: surfaceTotaleM2 ?? this.surfaceTotaleM2,
        surfaceIrrigueeM2: surfaceIrrigueeM2 ?? this.surfaceIrrigueeM2,
        typeSol: typeSol ?? this.typeSol,
        latitude: latitude ?? this.latitude,
        longitude: longitude ?? this.longitude,
        adresse: adresse ?? this.adresse,
      );

  static double? _nombre(dynamic v) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) : null);

  factory Parcelle.fromJson(Map<String, dynamic> json) => Parcelle(
        nom: (json['nom'] as String?)?.trim().isNotEmpty == true ? json['nom'] as String : 'Ma parcelle',
        culture: json['culture'] as String?,
        surfaceTotaleM2: _nombre(json['surface_totale_m2']),
        surfaceIrrigueeM2: _nombre(json['surface_irriguee_m2']),
        typeSol: json['type_sol'] as String?,
        latitude: _nombre(json['latitude']),
        longitude: _nombre(json['longitude']),
        adresse: json['adresse'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'parcelle': Config.parcelle,
        'nom': nom,
        'culture': culture,
        'surface_totale_m2': surfaceTotaleM2,
        'surface_irriguee_m2': surfaceIrrigueeM2,
        'type_sol': typeSol,
        'latitude': latitude,
        'longitude': longitude,
        'adresse': adresse,
      };

  static const _cle = 'parcelle';

  /// Copie enregistrée sur le téléphone (utilisée hors ligne et en simulation).
  static Future<Parcelle> chargerLocale() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final texte = prefs.getString(_cle);
      if (texte == null) return const Parcelle();
      return Parcelle.fromJson(jsonDecode(texte) as Map<String, dynamic>);
    } catch (_) {
      return const Parcelle();
    }
  }

  Future<void> enregistrerLocale() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cle, jsonEncode(toJson()));
    } catch (_) {
      // Stockage indisponible : la parcelle reste en mémoire.
    }
  }
}
