/// Réglages de l'irrigation envoyés à POST /settings/thresholds.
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

  Map<String, dynamic> toJson() => {
        'mode_automatique': modeAutomatique,
        'seuil_bas': seuilBas,
        'seuil_haut': seuilHaut,
      };
}
