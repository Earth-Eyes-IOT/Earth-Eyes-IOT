import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/previsions.dart';
import '../services/api_service.dart';
import '../widgets/carte_noeud.dart';
import '../widgets/graphique_mesure.dart';

/// Prévision d'irrigation (modèle 1), risque de maladies (modèle 2) et anomalies (modèle 3).
class PrevisionsScreen extends StatefulWidget {
  final ApiService api;

  const PrevisionsScreen({super.key, required this.api});

  @override
  State<PrevisionsScreen> createState() => _PrevisionsScreenState();
}

class _PrevisionsScreenState extends State<PrevisionsScreen> {
  late Future<PrevisionIrrigation> _irrigation;
  late Future<RisqueMaladie> _risque;
  late Future<List<Anomalie>> _anomalies;
  Timer? _rafraichissement;

  @override
  void initState() {
    super.initState();
    _charger();
    _rafraichissement = Timer.periodic(const Duration(seconds: 60), (_) {
      if (mounted) setState(_charger);
    });
  }

  void _charger() {
    _irrigation = widget.api.previsionIrrigation();
    _risque = widget.api.risqueMaladie();
    _anomalies = widget.api.anomalies();
  }

  @override
  void dispose() {
    _rafraichissement?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Prévisions et alertes'),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(_charger),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          setState(_charger);
          try {
            await _irrigation;
            await _risque;
            await _anomalies;
          } catch (_) {
            // Les erreurs sont affichées dans chaque section.
          }
        },
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            _Section<PrevisionIrrigation>(
              future: _irrigation,
              erreur: 'Prévision d\'irrigation indisponible',
              builder: (p) => _CarteIrrigation(prevision: p),
            ),
            _Section<RisqueMaladie>(
              future: _risque,
              erreur: 'Risque de maladies indisponible',
              builder: (r) => _CarteRisque(risque: r),
            ),
            _Section<List<Anomalie>>(
              future: _anomalies,
              erreur: 'Liste des anomalies indisponible',
              builder: (a) => _CarteAnomalies(anomalies: a),
            ),
          ],
        ),
      ),
    );
  }
}

/// Affiche une section dès que sa donnée arrive, sans bloquer les autres.
class _Section<T> extends StatelessWidget {
  final Future<T> future;
  final String erreur;
  final Widget Function(T) builder;

  const _Section({required this.future, required this.erreur, required this.builder});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Card(
            child: ListTile(leading: const Icon(Icons.cloud_off), title: Text(erreur)),
          );
        }
        if (!snapshot.hasData) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }
        return builder(snapshot.data as T);
      },
    );
  }
}

class _Titre extends StatelessWidget {
  final IconData icone;
  final String texte;
  final Widget? trailing;

  const _Titre({required this.icone, required this.texte, this.trailing});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icone, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(child: Text(texte, style: theme.textTheme.titleMedium)),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class _CarteIrrigation extends StatelessWidget {
  final PrevisionIrrigation prevision;

  const _CarteIrrigation({required this.prevision});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heure = DateFormat.Hm('fr_FR');
    final prochaine = prevision.heureProchaineIrrigation;

    return Column(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Titre(icone: Icons.water_drop, texte: 'Irrigation – ${CarteNoeud.nomNoeud(prevision.noeud)}'),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: prevision.irrigationRecommandee
                        ? theme.colorScheme.primaryContainer
                        : theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    prochaine != null
                        ? 'Prochaine irrigation vers ${heure.format(prochaine)}'
                            '${prevision.dureeMinutes != null ? ' pendant ${prevision.dureeMinutes} min' : ''}'
                        : 'Pas d\'irrigation prévue',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                const SizedBox(height: 8),
                Text(prevision.explication, style: theme.textTheme.bodyMedium),
                if (prevision.pluiePrevue) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.umbrella, size: 16),
                      const SizedBox(width: 4),
                      Text('Pluie prévue', style: theme.textTheme.bodySmall),
                    ],
                  ),
                ],
                const SizedBox(height: 4),
                Text('Calculé à ${heure.format(prevision.genereLe)}', style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ),
        GraphiqueMesure(
          titre: 'Humidité du sol prévue',
          unite: '%',
          couleur: Colors.brown,
          points: [for (final p in prevision.prevision) PointMesure(p.instant, p.humiditeSol)],
        ),
      ],
    );
  }
}

class _CarteRisque extends StatelessWidget {
  final RisqueMaladie risque;

  const _CarteRisque({required this.risque});

  static Color couleur(NiveauRisque niveau) {
    switch (niveau) {
      case NiveauRisque.faible:
        return Colors.green;
      case NiveauRisque.moyen:
        return Colors.orange;
      case NiveauRisque.eleve:
        return Colors.red;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = couleur(risque.niveau);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Titre(
              icone: Icons.coronavirus_outlined,
              texte: 'Risque de maladies',
              trailing: Chip(
                label: Text(risque.niveau.libelle, style: const TextStyle(color: Colors.white)),
                backgroundColor: c,
                side: BorderSide.none,
              ),
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: risque.score,
                minHeight: 10,
                color: c,
                backgroundColor: c.withAlpha(40),
              ),
            ),
            const SizedBox(height: 4),
            Text('Score : ${(risque.score * 100).round()} %', style: theme.textTheme.bodySmall),
            if (risque.facteurs.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Facteurs', style: theme.textTheme.labelLarge),
              for (final f in risque.facteurs) _Puce(texte: f),
            ],
            if (risque.conseils.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Conseils', style: theme.textTheme.labelLarge),
              for (final conseil in risque.conseils) _Puce(texte: conseil, icone: Icons.check_circle_outline),
            ],
          ],
        ),
      ),
    );
  }
}

class _Puce extends StatelessWidget {
  final String texte;
  final IconData icone;

  const _Puce({required this.texte, this.icone = Icons.circle});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 4, right: 8),
            child: Icon(icone, size: icone == Icons.circle ? 6 : 16, color: theme.colorScheme.primary),
          ),
          Expanded(child: Text(texte, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}

class _CarteAnomalies extends StatelessWidget {
  final List<Anomalie> anomalies;

  const _CarteAnomalies({required this.anomalies});

  static (IconData, Color) _style(Gravite g) {
    switch (g) {
      case Gravite.critique:
        return (Icons.error, Colors.red);
      case Gravite.alerte:
        return (Icons.warning_amber, Colors.orange);
      case Gravite.info:
        return (Icons.info_outline, Colors.blueGrey);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final format = DateFormat('dd/MM HH:mm', 'fr_FR');
    final triees = [...anomalies]..sort((a, b) {
        final g = b.gravite.index.compareTo(a.gravite.index);
        return g != 0 ? g : b.instant.compareTo(a.instant);
      });

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Titre(
              icone: Icons.sensors,
              texte: 'Anomalies détectées',
              trailing: Text('${anomalies.length}', style: theme.textTheme.titleMedium),
            ),
            const SizedBox(height: 8),
            if (triees.isEmpty)
              const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.check_circle, color: Colors.green),
                title: Text('Aucune anomalie'),
              ),
            for (final a in triees)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(_style(a.gravite).$1, color: _style(a.gravite).$2),
                title: Text('${a.libelleType} – ${CarteNoeud.nomNoeud(a.noeud)}'),
                subtitle: Text('${a.message}\n${format.format(a.instant)}'),
                isThreeLine: true,
              ),
          ],
        ),
      ),
    );
  }
}
