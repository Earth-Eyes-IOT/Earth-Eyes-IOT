import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../config.dart';
import '../models/mesure.dart';
import 'valeur_capteur.dart';

/// Carte affichant l'état et les dernières mesures d'un nœud.
class CarteNoeud extends StatelessWidget {
  final Mesure mesure;

  const CarteNoeud({super.key, required this.mesure});

  bool get _enLigne => DateTime.now().difference(mesure.timestamp) < Config.delaiHorsLigne;

  String get _nom {
    switch (mesure.noeud) {
      case 'noeud1':
        return 'Nœud 1 – maquette';
      case 'noeud2':
        return 'Nœud 2 – virtuel';
      case 'noeud3':
        return 'Nœud 3 – virtuel';
      default:
        return mesure.noeud;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enLigne = _enLigne;
    final heure = DateFormat.Hms('fr_FR').format(mesure.timestamp);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(_nom, style: theme.textTheme.titleMedium)),
                Icon(Icons.circle, size: 10, color: enLigne ? Colors.green : Colors.red),
                const SizedBox(width: 6),
                Text(enLigne ? 'En ligne' : 'Hors ligne', style: theme.textTheme.bodySmall),
              ],
            ),
            Text('Dernière mesure : $heure', style: theme.textTheme.bodySmall),
            const Divider(height: 20),
            ValeurCapteur(icone: Icons.grass, libelle: 'Humidité du sol 1', valeur: mesure.humiditeSol1, unite: '%'),
            const SizedBox(height: 6),
            ValeurCapteur(icone: Icons.grass, libelle: 'Humidité du sol 2', valeur: mesure.humiditeSol2, unite: '%'),
            const SizedBox(height: 6),
            ValeurCapteur(icone: Icons.thermostat, libelle: 'Température de l\'air', valeur: mesure.temperatureAir, unite: '°C'),
            const SizedBox(height: 6),
            ValeurCapteur(icone: Icons.water, libelle: 'Humidité de l\'air', valeur: mesure.humiditeAir, unite: '%', decimales: 0),
            if (mesure.pluie != null) ...[
              const SizedBox(height: 6),
              ValeurCapteur(icone: Icons.umbrella, libelle: 'Pluie', valeur: mesure.pluie! * 100, unite: '%', decimales: 0),
            ],
            if (mesure.niveauCuvePct != null) ...[
              const SizedBox(height: 6),
              ValeurCapteur(icone: Icons.propane_tank_outlined, libelle: 'Niveau de la cuve', valeur: mesure.niveauCuvePct, unite: '%', decimales: 0),
            ],
          ],
        ),
      ),
    );
  }
}
