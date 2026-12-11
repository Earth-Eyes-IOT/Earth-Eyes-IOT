import 'dart:async';

import 'package:flutter/material.dart';

import '../models/mesure.dart';
import '../models/reglages_irrigation.dart';
import '../services/api_service.dart';
import '../theme.dart';
import '../widgets/jauge_circulaire.dart';

/// Commande de la pompe, mode automatique et seuils d'irrigation.
class IrrigationScreen extends StatefulWidget {
  final ApiService api;

  /// Nœud qui pilote la pompe (le nœud réel de la maquette).
  final String noeudPompe;

  const IrrigationScreen({super.key, required this.api, this.noeudPompe = 'noeud1'});

  @override
  State<IrrigationScreen> createState() => _IrrigationScreenState();
}

class _IrrigationScreenState extends State<IrrigationScreen> {
  Mesure? _mesure;
  ReglagesIrrigation _reglages = const ReglagesIrrigation();
  StreamSubscription<Mesure>? _abonnement;
  bool _envoi = false;

  @override
  void initState() {
    super.initState();
    // Reprend les réglages enregistrés (serveur ou simulation).
    widget.api.lireReglages().then((r) {
      if (mounted) setState(() => _reglages = r);
    }).catchError((Object _) {});
    widget.api.dernieresMesures().then((m) {
      if (mounted) setState(() => _mesure = m[widget.noeudPompe]);
    }).catchError((Object _) {});
    _abonnement = widget.api.fluxDirect().where((m) => m.noeud == widget.noeudPompe).listen(
          (m) => setState(() => _mesure = m),
          onError: (Object _) {},
        );
  }

  @override
  void dispose() {
    _abonnement?.cancel();
    super.dispose();
  }

  void _message(String texte) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texte)));
  }

  Future<void> _commanderPompe(bool marche) async {
    setState(() => _envoi = true);
    try {
      await widget.api.commanderPompe(marche);
      _message(marche ? 'Pompe démarrée' : 'Pompe arrêtée');
    } catch (e) {
      _message(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Future<void> _enregistrer() async {
    try {
      await widget.api.enregistrerReglages(_reglages);
      _message('Réglages enregistrés');
    } catch (e) {
      _message('Échec de l\'enregistrement des réglages');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sombre = theme.brightness == Brightness.dark;
    final pompe = _mesure?.pompeEnMarche ?? false;
    final humidite = _mesure?.humiditeSolMoyenne;
    final cuve = _mesure?.niveauCuvePct;
    final cuveBasse = cuve != null && cuve <= 10;

    return Scaffold(
      appBar: AppBar(title: const Text('Irrigation')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: sombre ? theme.colorScheme.surfaceContainerHigh : const Color(0xFFEAF1F8),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    JaugeCirculaire(
                      valeur: cuve,
                      seuil: 10,
                      taille: 120,
                      epaisseur: 12,
                      couleur: cuveBasse ? Couleurs.critique : Couleurs.eau,
                      fond: Couleurs.eau.withAlpha(40),
                      couleurSeuil: Couleurs.critique,
                      libelleAccessible: 'Niveau de la cuve ${cuve?.round() ?? 'inconnu'} %',
                      centre: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(cuve == null ? '—' : '${cuve.round()} %',
                              style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800, height: 1)),
                          const SizedBox(height: 4),
                          Text('cuve', style: theme.textTheme.labelSmall),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: pompe ? Couleurs.eau : theme.colorScheme.outline,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(pompe ? 'Pompe en marche' : 'Pompe arrêtée',
                                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _reglages.modeAutomatique ? 'Mode automatique' : 'Mode manuel',
                            style: theme.textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Sol ${humidite?.round() ?? '—'} % · seuil ${_reglages.seuilBas.round()} %',
                            style: theme.textTheme.bodyMedium?.copyWith(color: Couleurs.terre, fontWeight: FontWeight.w600),
                          ),
                          if (cuveBasse) ...[
                            const SizedBox(height: 6),
                            Text('Cuve presque vide : remplissez-la.',
                                style: theme.textTheme.bodySmall?.copyWith(color: Couleurs.critique, fontWeight: FontWeight.w700)),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: Couleurs.eau, foregroundColor: Colors.white),
                        onPressed: _envoi || pompe || _reglages.modeAutomatique ? null : () => _commanderPompe(true),
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Démarrer'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _envoi || !pompe ? null : () => _commanderPompe(false),
                        icon: const Icon(Icons.stop),
                        label: const Text('Arrêter'),
                      ),
                    ),
                  ],
                ),
                if (_reglages.modeAutomatique)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text('En mode automatique, la pompe démarre et s\'arrête toute seule. '
                        'Désactivez-le ci-dessous pour la commander à la main.',
                        style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Arrosage automatique', style: theme.textTheme.titleMedium),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Activé'),
                    subtitle: const Text('La pompe suit l\'humidité du sol'),
                    value: _reglages.modeAutomatique,
                    onChanged: (v) => setState(() => _reglages = _reglages.copyWith(modeAutomatique: v)),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: _Seuil(titre: 'Démarre sous', valeur: _reglages.seuilBas)),
                      const SizedBox(width: 10),
                      Expanded(child: _Seuil(titre: 'S\'arrête au-dessus de', valeur: _reglages.seuilHaut)),
                    ],
                  ),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: Couleurs.terre,
                      thumbColor: Couleurs.terre,
                      inactiveTrackColor: Couleurs.terre.withAlpha(45),
                    ),
                    child: RangeSlider(
                      values: RangeValues(_reglages.seuilBas, _reglages.seuilHaut),
                      min: 0,
                      max: 100,
                      divisions: 20,
                      labels: RangeLabels('${_reglages.seuilBas.round()} %', '${_reglages.seuilHaut.round()} %'),
                      onChanged: (v) => setState(
                        () => _reglages = _reglages.copyWith(seuilBas: v.start, seuilHaut: v.end),
                      ),
                    ),
                  ),
                  Text('La zone entre les deux seuils est l\'humidité visée pour les plantes.',
                      style: theme.textTheme.bodySmall),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(onPressed: _enregistrer, child: const Text('Enregistrer les réglages')),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Seuil extends StatelessWidget {
  final String titre;
  final double valeur;

  const _Seuil({required this.titre, required this.valeur});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Couleurs.terre.withAlpha(22),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titre, style: theme.textTheme.bodySmall),
          const SizedBox(height: 2),
          Text('${valeur.round()} %',
              style: theme.textTheme.titleLarge?.copyWith(color: Couleurs.terre, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}
