/// Modèles des réponses de prévision (formats définis dans docs/contrats.md, section 5).
library;

double _nombre(dynamic v) => (v as num).toDouble();
DateTime _date(dynamic v) => DateTime.parse(v as String).toLocal();
List<String> _textes(dynamic v) => v == null ? const [] : (v as List).map((e) => e as String).toList();

/// Prévision d'humidité du sol et recommandation d'irrigation (modèle 1).
class PrevisionIrrigation {
  final String noeud;
  final double humiditeActuelle;
  final List<PointPrevision> prevision;
  final bool irrigationRecommandee;
  final DateTime? heureProchaineIrrigation;
  final int? dureeMinutes;
  final bool pluiePrevue;
  final String explication;
  final DateTime genereLe;

  const PrevisionIrrigation({
    required this.noeud,
    required this.humiditeActuelle,
    required this.prevision,
    required this.irrigationRecommandee,
    this.heureProchaineIrrigation,
    this.dureeMinutes,
    required this.pluiePrevue,
    required this.explication,
    required this.genereLe,
  });

  factory PrevisionIrrigation.fromJson(Map<String, dynamic> json) {
    return PrevisionIrrigation(
      noeud: json['noeud'] as String,
      humiditeActuelle: _nombre(json['humidite_actuelle']),
      prevision: (json['prevision'] as List)
          .map((e) => PointPrevision.fromJson(e as Map<String, dynamic>))
          .toList(),
      irrigationRecommandee: json['irrigation_recommandee'] as bool,
      heureProchaineIrrigation:
          json['heure_prochaine_irrigation'] == null ? null : _date(json['heure_prochaine_irrigation']),
      dureeMinutes: (json['duree_minutes'] as num?)?.toInt(),
      pluiePrevue: (json['pluie_prevue'] ?? false) as bool,
      explication: (json['explication'] ?? '') as String,
      genereLe: _date(json['genere_le']),
    );
  }
}

class PointPrevision {
  final DateTime instant;
  final double humiditeSol;

  const PointPrevision(this.instant, this.humiditeSol);

  factory PointPrevision.fromJson(Map<String, dynamic> json) =>
      PointPrevision(_date(json['timestamp']), _nombre(json['humidite_sol']));
}

enum NiveauRisque {
  faible('Faible'),
  moyen('Moyen'),
  eleve('Élevé');

  final String libelle;

  const NiveauRisque(this.libelle);

  static NiveauRisque depuis(String valeur) {
    switch (valeur) {
      case 'eleve':
      case 'élevé':
        return NiveauRisque.eleve;
      case 'moyen':
        return NiveauRisque.moyen;
      default:
        return NiveauRisque.faible;
    }
  }
}

/// Risque de maladies fongiques calculé à partir du microclimat (modèle 2).
class RisqueMaladie {
  final NiveauRisque niveau;
  final double score;
  final int heuresConditionsFavorables;
  final List<String> facteurs;
  final List<String> conseils;
  final DateTime genereLe;

  const RisqueMaladie({
    required this.niveau,
    required this.score,
    required this.heuresConditionsFavorables,
    required this.facteurs,
    required this.conseils,
    required this.genereLe,
  });

  factory RisqueMaladie.fromJson(Map<String, dynamic> json) {
    return RisqueMaladie(
      niveau: NiveauRisque.depuis(json['niveau'] as String),
      score: _nombre(json['score']).clamp(0.0, 1.0),
      heuresConditionsFavorables: ((json['heures_conditions_favorables'] ?? 0) as num).toInt(),
      facteurs: _textes(json['facteurs']),
      conseils: _textes(json['conseils']),
      genereLe: _date(json['genere_le']),
    );
  }
}

enum Gravite {
  info('Information'),
  alerte('Alerte'),
  critique('Critique');

  final String libelle;

  const Gravite(this.libelle);

  static Gravite depuis(String valeur) => Gravite.values.firstWhere(
        (g) => g.name == valeur,
        orElse: () => Gravite.info,
      );
}

/// Anomalie détectée par la passerelle (modèle 3).
class Anomalie {
  final String id;
  final String noeud;
  final String type;
  final String? capteur;
  final String message;
  final Gravite gravite;
  final DateTime instant;

  const Anomalie({
    required this.id,
    required this.noeud,
    required this.type,
    this.capteur,
    required this.message,
    required this.gravite,
    required this.instant,
  });

  factory Anomalie.fromJson(Map<String, dynamic> json) {
    return Anomalie(
      id: json['id'].toString(),
      noeud: json['noeud'] as String,
      type: json['type'] as String,
      capteur: json['capteur'] as String?,
      message: json['message'] as String,
      gravite: Gravite.depuis(json['gravite'] as String),
      instant: _date(json['timestamp']),
    );
  }

  String get libelleType {
    switch (type) {
      case 'capteur_defaillant':
        return 'Capteur défaillant';
      case 'valeur_aberrante':
        return 'Valeur aberrante';
      case 'pompe_sans_effet':
        return 'Pompe sans effet';
      case 'noeud_hors_ligne':
        return 'Nœud hors ligne';
      default:
        return type;
    }
  }
}

/// Une entrée du modèle de rendement, avec l'origine de sa valeur.
class EntreeModele {
  final String nom;
  final double valeur;
  final String unite;
  final String source;

  const EntreeModele({required this.nom, required this.valeur, this.unite = '', required this.source});

  factory EntreeModele.fromJson(Map<String, dynamic> json) => EntreeModele(
        nom: json['nom'] as String,
        valeur: _nombre(json['valeur']),
        unite: (json['unite'] ?? '') as String,
        source: (json['source'] ?? 'defaut') as String,
      );

  bool get vientDesCapteurs => source.contains('capteur');

  String get libelleSource {
    switch (source) {
      case 'capteur':
        return 'Capteur';
      case 'smap':
        return 'NASA SMAP';
      case 'nasa_power':
        return 'NASA POWER';
      case 'capteur+nasa_power':
        return 'Capteur + NASA';
      case 'soilgrids':
        return 'SoilGrids';
      case 'defaut':
        return 'Valeur par défaut';
      default:
        return source;
    }
  }
}

/// Rendement estimé par le modèle existant, alimenté par la fusion satellite + terrain.
class Rendement {
  final String culture;
  final double rendementQHa;
  final double basQHa;
  final double hautQHa;
  final double confiance;
  final List<EntreeModele> entrees;
  final DateTime genereLe;

  const Rendement({
    required this.culture,
    required this.rendementQHa,
    required this.basQHa,
    required this.hautQHa,
    required this.confiance,
    required this.entrees,
    required this.genereLe,
  });

  factory Rendement.fromJson(Map<String, dynamic> json) {
    final intervalle = (json['intervalle_q_ha'] as List?) ?? const [];
    final valeur = _nombre(json['rendement_q_ha']);
    return Rendement(
      culture: (json['culture'] ?? '') as String,
      rendementQHa: valeur,
      basQHa: intervalle.length == 2 ? _nombre(intervalle[0]) : valeur,
      hautQHa: intervalle.length == 2 ? _nombre(intervalle[1]) : valeur,
      confiance: _nombre(json['confiance'] ?? 0).clamp(0.0, 1.0),
      entrees: ((json['entrees'] ?? []) as List).map((e) => EntreeModele.fromJson(e as Map<String, dynamic>)).toList(),
      genereLe: _date(json['genere_le']),
    );
  }
}

/// Comparaison entre l'humidité mesurée par les capteurs et celle du satellite NASA SMAP.
class ComparaisonHumidite {
  final double? capteur;
  final double smap;
  final String sourceRetenue;
  final int? ageMesureSecondes;
  final String? dateSmap;
  final DateTime genereLe;

  const ComparaisonHumidite({
    required this.capteur,
    required this.smap,
    required this.sourceRetenue,
    this.ageMesureSecondes,
    this.dateSmap,
    required this.genereLe,
  });

  double? get ecart => capteur == null ? null : capteur! - smap;

  factory ComparaisonHumidite.fromJson(Map<String, dynamic> json) => ComparaisonHumidite(
        capteur: json['capteur'] == null ? null : _nombre(json['capteur']),
        smap: _nombre(json['smap']),
        sourceRetenue: (json['source_retenue'] ?? 'smap') as String,
        ageMesureSecondes: (json['age_mesure_s'] as num?)?.toInt(),
        dateSmap: json['date_smap'] as String?,
        genereLe: _date(json['genere_le']),
      );
}
