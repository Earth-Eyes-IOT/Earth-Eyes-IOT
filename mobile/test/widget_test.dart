import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:earth_eyes_iot/main.dart';
import 'package:earth_eyes_iot/models/mesure.dart';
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

  testWidgets('Le tableau de bord affiche les nœuds simulés', (tester) async {
    await tester.pumpWidget(EarthEyesApp(api: MockApiService()));
    await tester.pump();

    expect(find.text('Capteurs en direct'), findsOneWidget);
    expect(find.text('Nœud 1 – maquette'), findsOneWidget);

    // Ouverture de l'onglet Irrigation.
    await tester.tap(find.byIcon(Icons.water_drop_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Mode automatique'), findsOneWidget);

    // Retire l'application pour arrêter les minuteurs de la simulation.
    await tester.pumpWidget(const SizedBox());
  });
}
