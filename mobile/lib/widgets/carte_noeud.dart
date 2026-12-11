import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../config.dart';
import '../models/mesure.dart';
import 'valeur_capteur.dart';

/// Carte affichant l'état et les dernières mesures d'un nœud.
class CarteNoeud extends StatelessWidget {
  final Mesure mesure;

  /// Action au toucher de la carte (ouverture de l'historique).
  final VoidCallback? onTap;

  const CarteNoeud({super.key, required this.mesure, this.onTap});

  /// Nom lisible d'un nœud à partir de son identifiant.
  static String nomNoeud(String noeud) {
    switch (noeud) {
      case 'noeud1':
        return 'Nœud 1 – maquette';
      case 'noeud2':
        return 'Nœud 2 – virtuel';
      case 'noeud3':
        return 'Nœud 3 – virtuel';
      default:
        return noeud;
    }
  }

  bool get _enLigne => DateTime.now().difference(mesure.timestamp) < Config.delaiHorsLigne;

  String get _nom => nomNoeud(mesure.noeud);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enLigne = _enLigne;
    final heure = DateFormat.Hms('fr_FR').format(mesure.timestamp);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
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
            if (onTap != null) ...[
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text('Voir l\'historique', style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.primary)),
                  Icon(Icons.chevron_right, size: 18, color: theme.colorScheme.primary),
                ],
              ),
            ],
          ],
        ),
        ),
      ),
    );
  }
}
