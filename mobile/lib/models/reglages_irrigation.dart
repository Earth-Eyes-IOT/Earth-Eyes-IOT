/// Réglages de l'irrigation : GET et POST /settings/thresholds (docs/contrats.md, section 3).
class ReglagesIrrigation {
  final bool modeAutomatique;

  /// En dessous de ce seuil d'humidité du sol (%), l'irrigation démarre.
  final double seuilBas;

  /// Au-dessus de ce seuil (%), l'irrigation s'arrête.
  final double seuilHaut;

  const ReglagesIrrigation({
    this.modeAutomatique = true,
    this.seuilBas = 30,
    this.seuilHaut = 60,
  });

  ReglagesIrrigation copyWith({bool? modeAutomatique, double? seuilBas, double? seuilHaut}) {
    return ReglagesIrrigation(
      modeAutomatique: modeAutomatique ?? this.modeAutomatique,
      seuilBas: seuilBas ?? this.seuilBas,
      seuilHaut: seuilHaut ?? this.seuilHaut,
    );
  }

  factory ReglagesIrrigation.fromJson(Map<String, dynamic> json) => ReglagesIrrigation(
        modeAutomatique: (json['mode_auto'] ?? true) as bool,
        seuilBas: ((json['seuil_min'] ?? 30) as num).toDouble(),
        seuilHaut: ((json['seuil_max'] ?? 60) as num).toDouble(),
      );

  Map<String, dynamic> toJson() => {
        'mode_auto': modeAutomatique,
        'seuil_min': seuilBas,
        'seuil_max': seuilHaut,
      };
}
