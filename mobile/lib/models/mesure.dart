/// Une mesure envoyée par un nœud (format défini dans docs/contrats.md).
class Mesure {
  final String noeud;
  final String parcelle;
  final double? humiditeSol1;
  final double? humiditeSol2;
  final double? temperatureAir;
  final double? humiditeAir;
  final double? pluie;
  final double? niveauCuvePct;
  final String pompe;
  final DateTime timestamp;

  const Mesure({
    required this.noeud,
    required this.parcelle,
    this.humiditeSol1,
    this.humiditeSol2,
    this.temperatureAir,
    this.humiditeAir,
    this.pluie,
    this.niveauCuvePct,
    this.pompe = 'OFF',
    required this.timestamp,
  });

  bool get pompeEnMarche => pompe.toUpperCase() == 'ON';

  /// Moyenne des sondes d'humidité du sol disponibles.
  double? get humiditeSolMoyenne {
    final valeurs = [humiditeSol1, humiditeSol2].whereType<double>().toList();
    if (valeurs.isEmpty) return null;
    return valeurs.reduce((a, b) => a + b) / valeurs.length;
  }

  static double? _nombre(dynamic v) => v == null ? null : (v as num).toDouble();

  factory Mesure.fromJson(Map<String, dynamic> json) {
    return Mesure(
      noeud: json['noeud'] as String,
      parcelle: (json['parcelle'] ?? 'p1') as String,
      humiditeSol1: _nombre(json['humidite_sol_1']),
      humiditeSol2: _nombre(json['humidite_sol_2']),
      temperatureAir: _nombre(json['temperature_air']),
      humiditeAir: _nombre(json['humidite_air']),
      pluie: _nombre(json['pluie']),
      niveauCuvePct: _nombre(json['niveau_cuve_pct']),
      pompe: (json['pompe'] ?? 'OFF') as String,
      timestamp: DateTime.parse(json['timestamp'] as String).toLocal(),
    );
  }

  Map<String, dynamic> toJson() => {
        'noeud': noeud,
        'parcelle': parcelle,
        if (humiditeSol1 != null) 'humidite_sol_1': humiditeSol1,
        if (humiditeSol2 != null) 'humidite_sol_2': humiditeSol2,
        if (temperatureAir != null) 'temperature_air': temperatureAir,
        if (humiditeAir != null) 'humidite_air': humiditeAir,
        if (pluie != null) 'pluie': pluie,
        if (niveauCuvePct != null) 'niveau_cuve_pct': niveauCuvePct,
        'pompe': pompe,
        'timestamp': timestamp.toUtc().toIso8601String(),
      };
}
