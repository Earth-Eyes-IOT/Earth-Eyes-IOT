import 'dart:async';

import 'package:flutter/material.dart';

import '../models/mesure.dart';
import '../models/reglages_irrigation.dart';
import '../services/api_service.dart';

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
    final pompe = _mesure?.pompeEnMarche ?? false;
    final humidite = _mesure?.humiditeSolMoyenne;
    final cuve = _mesure?.niveauCuvePct;

    return Scaffold(
      appBar: AppBar(title: const Text('Irrigation')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Icon(Icons.water_drop, size: 56, color: pompe ? theme.colorScheme.primary : theme.disabledColor),
                  const SizedBox(height: 8),
                  Text(pompe ? 'Pompe en marche' : 'Pompe arrêtée', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _Indicateur(libelle: 'Humidité du sol', valeur: humidite, unite: '%'),
                      _Indicateur(libelle: 'Cuve', valeur: cuve, unite: '%'),
                    ],
                  ),
                  if (cuve != null) ...[
                    const SizedBox(height: 12),
                    LinearProgressIndicator(value: (cuve / 100).clamp(0.0, 1.0), minHeight: 8),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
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
                      padding: const EdgeInsets.only(top: 8),
                      child: Text('Désactivez le mode automatique pour démarrer la pompe à la main.',
                          style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
                    ),
                ],
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Mode automatique'),
                    subtitle: const Text('La pompe se déclenche selon l\'humidité du sol'),
                    value: _reglages.modeAutomatique,
                    onChanged: (v) => setState(() => _reglages = _reglages.copyWith(modeAutomatique: v)),
                  ),
                  const SizedBox(height: 8),
                  Text('Démarrer sous ${_reglages.seuilBas.round()} % d\'humidité'),
                  RangeSlider(
                    values: RangeValues(_reglages.seuilBas, _reglages.seuilHaut),
                    min: 0,
                    max: 100,
                    divisions: 20,
                    labels: RangeLabels('${_reglages.seuilBas.round()} %', '${_reglages.seuilHaut.round()} %'),
                    onChanged: (v) => setState(
                      () => _reglages = _reglages.copyWith(seuilBas: v.start, seuilHaut: v.end),
                    ),
                  ),
                  Text('Arrêter au-dessus de ${_reglages.seuilHaut.round()} % d\'humidité'),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.tonal(onPressed: _enregistrer, child: const Text('Enregistrer')),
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

class _Indicateur extends StatelessWidget {
  final String libelle;
  final double? valeur;
  final String unite;

  const _Indicateur({required this.libelle, required this.valeur, required this.unite});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(valeur == null ? '—' : '${valeur!.toStringAsFixed(0)} $unite', style: theme.textTheme.headlineSmall),
        Text(libelle, style: theme.textTheme.bodySmall),
      ],
    );
  }
}
