import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:earth_eyes_iot/main.dart';
import 'package:earth_eyes_iot/models/mesure.dart';
import 'package:earth_eyes_iot/models/previsions.dart';
import 'package:earth_eyes_iot/services/mock_api_service.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr_FR');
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

  testWidgets('Le tableau de bord affiche les nœuds simulés', (tester) async {
    await tester.pumpWidget(EarthEyesApp(api: MockApiService()));
    await tester.pump();

    expect(find.text('Capteurs en direct'), findsOneWidget);
    expect(find.text('Nœud 1 – maquette'), findsOneWidget);

    // Ouverture de l'onglet Irrigation.
    await tester.tap(find.byIcon(Icons.water_drop_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Mode automatique'), findsOneWidget);

    // Ouverture de l'onglet Prévisions.
    await tester.tap(find.byIcon(Icons.insights_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Prévisions et alertes'), findsOneWidget);
    expect(find.text('Irrigation – Nœud 1 – maquette'), findsOneWidget);

    // Ouverture de l'onglet Assistant et question sur les anomalies.
    await tester.tap(find.byIcon(Icons.chat_bubble_outline));
    await tester.pumpAndSettle();
    expect(find.text('Assistant de la parcelle'), findsOneWidget);
    await tester.tap(find.text('Y a-t-il des anomalies ?'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.textContaining('anomalie(s) détectée(s)'), findsOneWidget);

    // Retire l'application pour arrêter les minuteurs de la simulation.
    await tester.pumpWidget(const SizedBox());
  });
}
