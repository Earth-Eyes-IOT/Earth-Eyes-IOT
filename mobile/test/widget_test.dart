import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:earth_eyes_iot/config.dart';
import 'package:earth_eyes_iot/main.dart';
import 'package:earth_eyes_iot/models/mesure.dart';
import 'package:earth_eyes_iot/models/parcelle.dart';
import 'package:earth_eyes_iot/models/previsions.dart';
import 'package:earth_eyes_iot/models/reglages_irrigation.dart';
import 'package:earth_eyes_iot/services/auth_service.dart';
import 'package:earth_eyes_iot/services/mock_api_service.dart';

/// Connexion simulée, sans Firebase.
class FauxAuth implements ServiceAuth {
  @override
  Utilisateur? utilisateur;
  final _changements = StreamController<Utilisateur?>.broadcast();

  FauxAuth({this.utilisateur});

  @override
  Stream<Utilisateur?> get changements async* {
    yield utilisateur;
    yield* _changements.stream;
  }

  @override
  Future<void> connexionEmail(String email, String motDePasse) async {
    utilisateur = Utilisateur(id: '1', email: email);
    _changements.add(utilisateur);
  }

  @override
  Future<void> inscriptionEmail(String email, String motDePasse) => connexionEmail(email, motDePasse);

  @override
  Future<void> connexionGoogle() async => throw const ErreurAuth('Connexion Google annulée.');

  @override
  Future<void> motDePasseOublie(String email) async {}

  @override
  Future<void> deconnexion() async {
    utilisateur = null;
    _changements.add(null);
  }

  @override
  Future<String?> jeton() async => utilisateur == null ? null : 'jeton-test';
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr_FR');
    SharedPreferences.setMockInitialValues({});
  });

  test('La parcelle se lit et s\'écrit au format du contrat', () {
    final p = Parcelle.fromJson({
      'nom': 'Champ du nord',
      'culture': 'Blé',
      'surface_totale_m2': 500,
      'surface_irriguee_m2': '120',
      'type_sol': 'limoneux',
      'latitude': 33.89,
      'longitude': -5.55,
    });
    expect(p.estComplete, isTrue);
    expect(p.surfaceIrrigueeM2, 120);
    expect(p.litresPour(5), 600);
    expect(p.toJson()['parcelle'], 'p1');
    expect(const Parcelle().estComplete, isFalse);
  });

  testWidgets('Sans compte, seul l\'écran de connexion est visible', (tester) async {
    final auth = FauxAuth();
    await tester.pumpWidget(EarthEyesApp(api: MockApiService(), auth: auth));
    await tester.pump();

    expect(find.text('Continuer avec Google'), findsOneWidget);
    expect(find.text('Ma parcelle'), findsNothing);

    // Formulaire vide : messages d'erreur.
    await tester.tap(find.text('Se connecter'));
    await tester.pump();
    expect(find.text('Saisissez votre e-mail.'), findsOneWidget);

    // Connexion : l'application s'ouvre.
    await tester.enterText(find.byType(TextFormField).at(0), 'test@exemple.ma');
    await tester.enterText(find.byType(TextFormField).at(1), 'motdepasse1');
    await tester.tap(find.text('Se connecter'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Ma parcelle'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  test('Une mesure se lit depuis le JSON du contrat', () {
    final m = Mesure.fromJson({
      'noeud': 'noeud1',
      'parcelle': 'p1',
      'humidite_sol_1': 20,
      'humidite_sol_2': 30.0,
      'temperature_air': 24.1,
      'humidite_air': 55,
      'niveau_cuve_pct': 68,
      'pompe': 'ON',
      'timestamp': '2026-12-11T15:30:00Z',
    });
    expect(m.noeud, 'noeud1');
    expect(m.humiditeSolMoyenne, 25);
    expect(m.pompeEnMarche, isTrue);
    expect(m.pluie, isNull);
  });

  test('Les réponses de prévision se lisent depuis le JSON du contrat', () {
    final r = RisqueMaladie.fromJson({
      'niveau': 'eleve',
      'score': 0.8,
      'heures_conditions_favorables': 6,
      'facteurs': ['Air très humide'],
      'conseils': ['Reporter l\'irrigation'],
      'genere_le': '2026-12-11T15:30:00Z',
    });
    expect(r.niveau, NiveauRisque.eleve);
    expect(r.conseils, hasLength(1));

    final a = Anomalie.fromJson({
      'id': 'a-42',
      'noeud': 'noeud1',
      'type': 'valeur_aberrante',
      'capteur': 'humidite_sol_2',
      'message': 'Sonde débranchée ?',
      'gravite': 'critique',
      'timestamp': '2026-12-11T15:28:00Z',
    });
    expect(a.gravite, Gravite.critique);
    expect(a.libelleType, 'Valeur aberrante');

    final p = PrevisionIrrigation.fromJson({
      'noeud': 'noeud1',
      'humidite_actuelle': 32.5,
      'prevision': [
        {'timestamp': '2026-12-11T16:00:00Z', 'humidite_sol': 31.8},
      ],
      'irrigation_recommandee': false,
      'heure_prochaine_irrigation': null,
      'pluie_prevue': true,
      'explication': 'Pluie prévue',
      'genere_le': '2026-12-11T15:30:00Z',
    });
    expect(p.heureProchaineIrrigation, isNull);
    expect(p.prevision.single.humiditeSol, 31.8);
  });

  test('Les réglages utilisent les noms de champs du serveur', () {
    const r = ReglagesIrrigation(modeAutomatique: false, seuilBas: 25, seuilHaut: 40);
    expect(r.toJson(), {'mode_auto': false, 'seuil_min': 25.0, 'seuil_max': 40.0});
    final lu = ReglagesIrrigation.fromJson({'seuil_min': 25.0, 'seuil_max': 40.0, 'mode_auto': true});
    expect(lu.seuilBas, 25);
    expect(lu.modeAutomatique, isTrue);
  });

  test('Les adresses du serveur sont normalisées', () {
    expect(Config.normaliserAdresse('192.168.1.20:8000/'), 'http://192.168.1.20:8000');
    expect(Config.normaliserAdresse(' https://serveur.local '), 'https://serveur.local');
    Config.apiBaseUrl = 'https://serveur.local';
    expect(Config.wsUrl, 'wss://serveur.local/ws/live');
    Config.apiBaseUrl = Config.adresseParDefaut;
  });

  test('Le rendement et la comparaison se lisent depuis le JSON du contrat', () {
    final r = Rendement.fromJson({
      'culture': 'blé',
      'rendement_q_ha': 32.4,
      'intervalle_q_ha': [27.1, 37.8],
      'confiance': 0.78,
      'entrees': [
        {'nom': 'Humidité du sol', 'valeur': 27.4, 'unite': '%', 'source': 'capteur'},
        {'nom': 'NDVI', 'valeur': 0.5, 'source': 'defaut'},
      ],
      'genere_le': '2026-12-11T15:30:00Z',
    });
    expect(r.basQHa, 27.1);
    expect(r.entrees.where((e) => e.vientDesCapteurs), hasLength(1));

    final c = ComparaisonHumidite.fromJson({
      'capteur': 27.4,
      'smap': 18.2,
      'source_retenue': 'capteur',
      'genere_le': '2026-12-11T15:30:00Z',
    });
    expect(c.ecart, closeTo(9.2, 0.001));
  });

  testWidgets('Le tableau de bord affiche les nœuds simulés', (tester) async {
    final auth = FauxAuth(utilisateur: const Utilisateur(id: '1', email: 'test@exemple.ma'));
    await tester.pumpWidget(EarthEyesApp(api: MockApiService(), auth: auth));
    await tester.pump();
    await tester.pump();

    expect(find.text('Ma parcelle'), findsOneWidget);
    expect(find.text('Arroser'), findsOneWidget);
    expect(find.text('Données d\'exemple'), findsOneWidget);
    expect(find.text('Humidité air'), findsOneWidget);

    // Ouverture de l'onglet Irrigation.
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.byIcon(Icons.water_drop_outlined)));
    await tester.pumpAndSettle();
    expect(find.text('Mode automatique'), findsOneWidget);

    // Ouverture de l'onglet Prévisions.
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.byIcon(Icons.insights_outlined)));
    await tester.pumpAndSettle();
    expect(find.text('Prévisions et alertes'), findsOneWidget);
    expect(find.text('En résumé'), findsOneWidget);
    expect(find.text('Irrigation – Nœud 1 – maquette'), findsOneWidget);

    // Ouverture de l'onglet Assistant et question sur les anomalies.
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.byIcon(Icons.chat_bubble_outline)));
    await tester.pumpAndSettle();
    expect(find.text('Assistant de la parcelle'), findsOneWidget);
    await tester.ensureVisible(find.text('Y a-t-il des anomalies ?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Y a-t-il des anomalies ?'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.textContaining('anomalie(s) détectée(s)'), findsOneWidget);

    // Retire l'application pour arrêter les minuteurs de la simulation.
    await tester.pumpWidget(const SizedBox());
  });
}
