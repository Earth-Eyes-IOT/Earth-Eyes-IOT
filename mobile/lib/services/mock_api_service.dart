import 'dart:async';
import 'dart:math';

import '../config.dart';
import '../models/chat.dart';
import '../models/mesure.dart';
import '../models/parcelle.dart';
import '../models/previsions.dart';
import '../models/reglages_irrigation.dart';
import 'api_service.dart';

/// Données simulées : permet de développer l'application sans serveur ni capteurs.
/// Le sol sèche lentement ; quand la pompe tourne, il s'humidifie et la cuve se vide.
class MockApiService implements ApiService {
  final _aleatoire = Random();
  final _controleur = StreamController<Mesure>.broadcast();
  final Map<String, Mesure> _dernieres = {};
  Timer? _minuteur;
  bool _pompe = false;
  ReglagesIrrigation _reglages = const ReglagesIrrigation();

  final Map<String, double> _sol = {'noeud1': 42, 'noeud2': 35, 'noeud3': 50};
  double _cuve = 80;
  int _ticks = 0;

  MockApiService() {
    for (final noeud in _sol.keys) {
      _dernieres[noeud] = _genererMesure(noeud);
    }
    _minuteur = Timer.periodic(const Duration(seconds: 3), (_) => _tick());
  }

  double _bruit(double amplitude) => (_aleatoire.nextDouble() - 0.5) * 2 * amplitude;

  void _tick() {
    _ticks++;
    for (final noeud in _sol.keys) {
      var h = _sol[noeud]!;
      h += _pompe && noeud == 'noeud1' ? 2.5 : -0.4 + _bruit(0.2);
      _sol[noeud] = h.clamp(5.0, 95.0);
    }
    if (_pompe) _cuve = (_cuve - 1.5).clamp(0.0, 100.0);
    if (_reglages.modeAutomatique) {
      final h = _sol['noeud1']!;
      if (!_pompe && h < _reglages.seuilBas && _cuve > 5) _pompe = true;
      if (_pompe && (h > _reglages.seuilHaut || _cuve <= 5)) _pompe = false;
    }
    for (final noeud in _sol.keys) {
      final m = _genererMesure(noeud);
      _dernieres[noeud] = m;
      _controleur.add(m);
    }
  }

  Mesure _genererMesure(String noeud, {DateTime? instant}) {
    final h = _sol[noeud]!;
    return Mesure(
      noeud: noeud,
      parcelle: Config.parcelle,
      humiditeSol1: double.parse((h + _bruit(1)).toStringAsFixed(1)),
      humiditeSol2: double.parse((h + 4 + _bruit(1)).toStringAsFixed(1)),
      temperatureAir: double.parse((23 + _bruit(1.5)).toStringAsFixed(1)),
      humiditeAir: double.parse(_humiditeAir().toStringAsFixed(0)),
      pluie: 0,
      niveauCuvePct: noeud == 'noeud1' ? double.parse(_cuve.toStringAsFixed(0)) : null,
      pompe: noeud == 'noeud1' && _pompe ? 'ON' : 'OFF',
      timestamp: instant ?? DateTime.now(),
    );
  }

  @override
  Future<Map<String, Mesure>> dernieresMesures() async => Map.of(_dernieres);

  @override
  Stream<Mesure> fluxDirect() => _controleur.stream;

  @override
  Future<List<Mesure>> historique(String noeud, {Duration periode = const Duration(hours: 24)}) async {
    final maintenant = DateTime.now();
    const points = 48;
    final pas = periode ~/ points;
    final base = _sol[noeud] ?? 40;
    return List.generate(points, (i) {
      final instant = maintenant.subtract(pas * (points - i));
      final h = base + 15 * sin(i / 6) + _bruit(2);
      return Mesure(
        noeud: noeud,
        parcelle: Config.parcelle,
        humiditeSol1: h,
        humiditeSol2: h + 4 + _bruit(1),
        temperatureAir: 20 + 5 * sin(i / 8) + _bruit(0.5),
        humiditeAir: 55 + 10 * cos(i / 8) + _bruit(2),
        niveauCuvePct: noeud == 'noeud1' ? 100 - i * 1.2 : null,
        timestamp: instant,
      );
    });
  }

  @override
  Future<void> commanderPompe(bool marche) async {
    if (marche && _cuve <= 5) {
      throw Exception('Cuve vide : la pompe ne peut pas démarrer.');
    }
    _pompe = marche;
    _tick();
  }

  @override
  Future<ReglagesIrrigation> lireReglages() async => _reglages;

  @override
  Future<void> enregistrerReglages(ReglagesIrrigation reglages) async {
    _reglages = reglages;
  }

  /// Humidité de l'air qui varie lentement (cycle d'environ 9 minutes) pour faire évoluer le risque.
  double _humiditeAir() => (65 + 25 * sin(_ticks / 30) + _bruit(3)).clamp(20.0, 100.0);

  @override
  Future<PrevisionIrrigation> previsionIrrigation() async {
    final maintenant = DateTime.now();
    final actuelle = _sol['noeud1']!;
    const pas = Duration(minutes: 30);
    const baisseParPas = 1.6;
    final points = <PointPrevision>[];
    DateTime? prochaine;
    for (var i = 1; i <= 12; i++) {
      final h = (actuelle - baisseParPas * i).clamp(5.0, 95.0);
      final instant = maintenant.add(pas * i);
      points.add(PointPrevision(instant, h));
      if (prochaine == null && h < _reglages.seuilBas) prochaine = instant;
    }
    final recommandee = !_pompe && prochaine != null;
    final String explication;
    if (_pompe) {
      explication = 'Irrigation en cours : l\'humidité du sol remonte.';
    } else if (prochaine == null) {
      explication = 'L\'humidité du sol restera au-dessus du seuil de ${_reglages.seuilBas.round()} % '
          'pendant les 6 prochaines heures. Aucune irrigation nécessaire.';
    } else {
      explication = 'Le sol passera sous le seuil de ${_reglages.seuilBas.round()} % '
          'et aucune pluie n\'est prévue.';
    }
    return PrevisionIrrigation(
      noeud: 'noeud1',
      humiditeActuelle: actuelle,
      prevision: [PointPrevision(maintenant, actuelle), ...points],
      irrigationRecommandee: recommandee,
      heureProchaineIrrigation: _pompe ? null : prochaine,
      dureeMinutes: recommandee ? 5 : null,
      pluiePrevue: false,
      explication: explication,
      genereLe: maintenant,
    );
  }

  @override
  Future<RisqueMaladie> risqueMaladie() async {
    final humidite = _dernieres['noeud1']?.humiditeAir ?? 60;
    final temperature = _dernieres['noeud1']?.temperatureAir ?? 22;
    final temperatureFavorable = temperature >= 15 && temperature <= 25;
    var score = ((humidite - 50) / 45).clamp(0.0, 1.0);
    if (!temperatureFavorable) score *= 0.5;
    final niveau = score >= 0.66
        ? NiveauRisque.eleve
        : score >= 0.33
            ? NiveauRisque.moyen
            : NiveauRisque.faible;
    final heures = (score * 8).round();
    return RisqueMaladie(
      niveau: niveau,
      score: score,
      heuresConditionsFavorables: heures,
      facteurs: [
        'Humidité de l\'air : ${humidite.round()} %',
        if (humidite > 85) 'Air très humide depuis environ $heures h',
        temperatureFavorable
            ? 'Température favorable aux champignons (${temperature.toStringAsFixed(1)} °C)'
            : 'Température peu favorable aux champignons (${temperature.toStringAsFixed(1)} °C)',
      ],
      conseils: switch (niveau) {
        NiveauRisque.faible => ['Aucune action nécessaire'],
        NiveauRisque.moyen => ['Éviter d\'irriguer le soir', 'Surveiller l\'apparition de taches sur les feuilles'],
        NiveauRisque.eleve => [
            'Reporter l\'irrigation',
            'Aérer la parcelle si possible',
            'Envisager un traitement préventif',
          ],
      },
      genereLe: DateTime.now(),
    );
  }

  @override
  Future<List<Anomalie>> anomalies() async {
    final maintenant = DateTime.now();
    return [
      if (_cuve <= 20)
        Anomalie(
          id: 'cuve',
          noeud: 'noeud1',
          type: 'capteur_defaillant',
          capteur: 'niveau_cuve_pct',
          message: 'Niveau de la cuve bas (${_cuve.round()} %) : remplir la cuve.',
          gravite: _cuve <= 5 ? Gravite.critique : Gravite.alerte,
          instant: maintenant,
        ),
      Anomalie(
        id: 'a-1',
        noeud: 'noeud3',
        type: 'valeur_aberrante',
        capteur: 'humidite_sol_2',
        message: 'Humidité du sol 2 passée de 48 % à 0 % en 3 secondes : sonde débranchée ?',
        gravite: Gravite.alerte,
        instant: maintenant.subtract(const Duration(minutes: 42)),
      ),
      Anomalie(
        id: 'a-2',
        noeud: 'noeud2',
        type: 'noeud_hors_ligne',
        message: 'Le nœud 2 n\'a rien envoyé pendant 2 minutes, puis s\'est reconnecté.',
        gravite: Gravite.info,
        instant: maintenant.subtract(const Duration(hours: 3)),
      ),
    ];
  }

  @override
  Future<ComparaisonHumidite> comparaisonHumidite() async {
    final capteur = _dernieres['noeud1']?.humiditeSolMoyenne;
    return ComparaisonHumidite(
      capteur: capteur,
      smap: 18.2,
      sourceRetenue: capteur != null ? 'capteur' : 'smap',
      ageMesureSecondes: _dernieres['noeud1'] == null
          ? null
          : DateTime.now().difference(_dernieres['noeud1']!.timestamp).inSeconds,
      dateSmap: DateTime.now().subtract(const Duration(days: 1)).toIso8601String().substring(0, 10),
      genereLe: DateTime.now(),
    );
  }

  @override
  Future<Rendement> rendement() async {
    final humidite = _dernieres['noeud1']?.humiditeSolMoyenne ?? 25;
    // Rendement plus faible quand le sol s'éloigne de l'humidité idéale (environ 28 %).
    final facteur = (1 - (humidite - 28).abs() / 60).clamp(0.5, 1.0);
    final valeur = 38 * facteur;
    return Rendement(
      culture: 'blé',
      rendementQHa: valeur,
      basQHa: valeur * 0.84,
      hautQHa: valeur * 1.16,
      confiance: 0.78,
      entrees: [
        EntreeModele(nom: 'Humidité du sol', valeur: humidite, unite: '%', source: 'capteur'),
        const EntreeModele(nom: 'Degrés-jours cumulés', valeur: 1450, unite: '°C·j', source: 'capteur+nasa_power'),
        const EntreeModele(nom: 'Pluie de la saison', valeur: 312, unite: 'mm', source: 'nasa_power'),
        const EntreeModele(nom: 'Argile', valeur: 36, unite: '%', source: 'soilgrids'),
        const EntreeModele(nom: 'pH du sol', valeur: 7.3, source: 'soilgrids'),
        const EntreeModele(nom: 'NDVI', valeur: 0.5, source: 'defaut'),
      ],
      genereLe: DateTime.now(),
    );
  }

  @override
  Future<ReponseAgent> envoyerQuestion(
    String question,
    List<MessageChat> historique, {
    PieceJointe? image,
    PieceJointe? audio,
  }) async {
    await Future.delayed(const Duration(milliseconds: 900));
    if (image != null) return _analysePhoto();
    if (audio != null && question.trim().isEmpty) {
      final secondes = audio.duree?.inSeconds ?? 0;
      return ReponseAgent(
        texte: '**Message vocal reçu** (${secondes}s).\n\n'
            'En mode simulation, la voix n\'est pas transcrite. Avec le serveur, l\'agent écoute votre message '
            'et y répond comme à une question écrite.',
        outils: const [OutilExecute(nom: 'transcrire_audio', libelle: 'Écoute du message vocal')],
      );
    }
    final q = question.toLowerCase();
    bool contient(List<String> mots) => mots.any(q.contains);

    if (contient(['démarre', 'demarre', 'allume', 'lance', 'active']) && contient(['pompe', 'irrigation', 'arros'])) {
      return const ReponseAgent(
        texte: 'Je peux démarrer la pompe de la maquette. Confirmez-vous le démarrage de l\'irrigation ?',
        outils: [OutilExecute(nom: 'commander_pompe', libelle: 'Commande de la pompe', resume: 'En attente de confirmation')],
        action: 'confirmer_pompe',
        donneesAction: {'action': 'ON'},
      );
    }
    if (contient(['arros', 'irrig', 'eau'])) {
      final p = await previsionIrrigation();
      final m = _dernieres['noeud1'];
      return ReponseAgent(
        texte: '**Humidité du sol actuelle : ${p.humiditeActuelle.toStringAsFixed(1)} %** (capteurs de la maquette).\n\n'
            '${p.explication}\n\n'
            '${p.irrigationRecommandee ? '**Conseil : prévoir une irrigation de ${p.dureeMinutes} min.**' : '**Conseil : pas besoin d\'arroser pour le moment.**'}'
            '${m?.niveauCuvePct != null ? '\n\nNiveau de la cuve : ${m!.niveauCuvePct!.round()} %.' : ''}',
        outils: const [
          OutilExecute(nom: 'lire_capteurs', libelle: 'Lecture des capteurs'),
          OutilExecute(nom: 'prevoir_humidite_sol', libelle: 'Prévision de l\'humidité du sol'),
          OutilExecute(nom: 'decider_irrigation', libelle: 'Décision d\'irrigation'),
        ],
      );
    }
    if (contient(['maladie', 'champignon', 'risque', 'feuille'])) {
      final r = await risqueMaladie();
      return ReponseAgent(
        texte: '**Risque de maladies : ${r.niveau.libelle.toLowerCase()}** (score ${(r.score * 100).round()} %).\n\n'
            '${r.facteurs.map((f) => '- $f').join('\n')}\n\n**Conseils :**\n${r.conseils.map((c) => '- $c').join('\n')}',
        outils: const [
          OutilExecute(nom: 'lire_capteurs', libelle: 'Lecture des capteurs'),
          OutilExecute(nom: 'evaluer_risque_maladies', libelle: 'Évaluation du risque de maladies'),
        ],
      );
    }
    if (contient(['anomal', 'panne', 'problème', 'probleme', 'défaill'])) {
      final a = await anomalies();
      return ReponseAgent(
        texte: a.isEmpty
            ? '**Aucune anomalie détectée.** Tous les capteurs fonctionnent normalement.'
            : '**${a.length} anomalie(s) détectée(s) :**\n${a.map((x) => '- **${x.libelleType}** : ${x.message}').join('\n')}',
        outils: const [OutilExecute(nom: 'detecter_anomalies', libelle: 'Détection d\'anomalies')],
      );
    }
    if (contient(['smap', 'satellite', 'nasa'])) {
      final capteur = _sol['noeud1']!;
      const smap = 18.2;
      return ReponseAgent(
        texte: '**Comparaison satellite / terrain :**\n'
            '- Capteurs de la maquette : ${capteur.toStringAsFixed(1)} %\n'
            '- NASA SMAP (maille de 9 km) : $smap %\n\n'
            'Écart de ${(capteur - smap).abs().toStringAsFixed(1)} points : le satellite donne une moyenne régionale, '
            'le capteur mesure la parcelle elle-même. Pour décider d\'irriguer, la mesure locale est prioritaire.',
        outils: const [
          OutilExecute(nom: 'lire_capteurs', libelle: 'Lecture des capteurs'),
          OutilExecute(nom: 'check_smap_moisture', libelle: 'Humidité NASA SMAP'),
        ],
      );
    }
    if (contient(['capteur', 'mesure', 'température', 'temperature', 'humidité', 'humidite', 'état', 'etat'])) {
      final lignes = _dernieres.values.map((m) {
        final enLigne = DateTime.now().difference(m.timestamp) < Config.delaiHorsLigne;
        return '- **${m.noeud}** (${enLigne ? 'en ligne' : 'hors ligne'}) : sol ${m.humiditeSolMoyenne?.toStringAsFixed(1) ?? '—'} %, '
            'air ${m.temperatureAir?.toStringAsFixed(1) ?? '—'} °C et ${m.humiditeAir?.round() ?? '—'} %';
      }).join('\n');
      return ReponseAgent(
        texte: '**Dernières mesures :**\n$lignes',
        outils: const [
          OutilExecute(nom: 'lire_capteurs', libelle: 'Lecture des capteurs'),
          OutilExecute(nom: 'etat_reseau', libelle: 'État du réseau'),
        ],
      );
    }
    return const ReponseAgent(
      texte: 'Je suis l\'assistant de la parcelle connectée. Je peux vous aider à :\n'
          '- savoir s\'il faut **arroser**\n'
          '- évaluer le **risque de maladies**\n'
          '- vérifier les **capteurs** et les **anomalies**\n'
          '- comparer les capteurs avec le **satellite SMAP**\n'
          '- **démarrer la pompe** (avec votre confirmation)',
      outils: [OutilExecute(nom: 'consult_rag_knowledge', libelle: 'Base de connaissances agronomiques')],
    );
  }

  /// Diagnostic d'exemple : en simulation, la photo n'est pas réellement analysée.
  Future<ReponseAgent> _analysePhoto() async {
    final r = await risqueMaladie();
    return ReponseAgent(
      texte: '**Analyse de la photo (exemple de simulation)**\n\n'
          '- **Maladie probable :** oïdium (taches blanches poudreuses), confiance moyenne\n'
          '- **Autres possibilités :** mildiou, carence en azote\n\n'
          '**Risque mesuré par les capteurs :** ${r.niveau.libelle.toLowerCase()} (${(r.score * 100).round()} %).\n\n'
          '**Conseils :**\n'
          '- Retirer les feuilles touchées\n'
          '- Arroser au pied, jamais sur les feuilles\n'
          '- Prendre une nouvelle photo dans 3 jours pour suivre l\'évolution\n\n'
          'Avec le serveur, la photo est analysée par le modèle de vision de l\'agent.',
      outils: const [
        OutilExecute(nom: 'analyser_photo', libelle: 'Analyse de la photo'),
        OutilExecute(nom: 'evaluer_risque_maladies', libelle: 'Risque de maladies'),
      ],
    );
  }

  @override
  Future<Parcelle> lireParcelle() => Parcelle.chargerLocale();

  @override
  Future<void> enregistrerParcelle(Parcelle parcelle) => parcelle.enregistrerLocale();

  @override
  void fermer() {
    _minuteur?.cancel();
    _controleur.close();
  }
}
