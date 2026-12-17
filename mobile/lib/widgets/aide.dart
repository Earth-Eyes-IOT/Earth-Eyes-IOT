import 'package:flutter/material.dart';

import '../theme.dart';

/// Petite explication affichée en bas de l'écran quand on touche une valeur.
void afficherAide(BuildContext context, {required IconData icone, required String titre, required String texte}) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icone, size: 32, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(titre, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 6),
                  Text(texte, style: Theme.of(context).textTheme.bodyLarge),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// « Comment ça marche ? » : d'où vient chaque valeur, en quelques mots.
void afficherCommentCaMarche(BuildContext context) {
  const lignes = [
    (Icons.grass, Couleurs.terre, 'Humidité du sol', 'Eau dans la terre, mesurée par un capteur planté dans la parcelle.'),
    (Icons.water, Couleurs.eau, 'Eau en réserve', 'Ce qui reste dans la cuve qui sert à arroser.'),
    (Icons.thermostat, Couleurs.air, 'Température et humidité air', 'Mesurées par un capteur au-dessus des plantes.'),
    (Icons.sensors, Couleurs.ok, 'Capteurs', 'Nœud 1 : la maquette. Nœuds 2 et 3 : capteurs simulés.'),
    (Icons.auto_awesome, Couleurs.olive, 'Prévisions', 'Calculées par l\'intelligence artificielle à partir des capteurs et de la météo.'),
    (Icons.shower, Couleurs.eau, 'Arrosage', 'Automatique sous le seuil, ou à la main depuis l\'onglet Irrigation.'),
  ];
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) {
      final theme = Theme.of(context);
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Comment ça marche ?', style: theme.textTheme.titleLarge),
              const SizedBox(height: 16),
              for (final (icone, couleur, titre, texte) in lignes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: couleur.withAlpha(30),
                        child: Icon(icone, color: couleur),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(titre, style: theme.textTheme.titleSmall),
                            const SizedBox(height: 2),
                            Text(texte, style: theme.textTheme.bodyMedium),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              Text('Astuce : touchez une valeur pour savoir ce qu\'elle veut dire.', style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      );
    },
  );
}
