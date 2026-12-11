import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/previsions.dart';
import '../services/api_service.dart';
import '../theme.dart';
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
  late Future<ComparaisonHumidite> _comparaison;
  late Future<Rendement> _rendement;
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
    _comparaison = widget.api.comparaisonHumidite();
    _rendement = widget.api.rendement();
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
            await _comparaison;
            await _rendement;
          } catch (_) {
            // Les erreurs sont affichées dans chaque section.
          }
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            _Section<PrevisionIrrigation>(
              future: _irrigation,
              erreur: 'Prévision d\'irrigation indisponible',
              builder: (p) => _CarteIrrigation(prevision: p),
            ),
            _Section<ComparaisonHumidite>(
              future: _comparaison,
              erreur: 'Comparaison satellite / terrain indisponible',
              builder: (c) => _CarteComparaison(comparaison: c),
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
            _Section<Rendement>(
              future: _rendement,
              erreur: 'Rendement estimé indisponible',
              builder: (r) => _CarteRendement(rendement: r),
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
                        ? Couleurs.eau.withAlpha(30)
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
          couleur: Couleurs.terre,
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
        return Couleurs.ok;
      case NiveauRisque.moyen:
        return Couleurs.attention;
      case NiveauRisque.eleve:
        return Couleurs.critique;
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
        return (Icons.error, Couleurs.critique);
      case Gravite.alerte:
        return (Icons.warning_amber, Couleurs.attention);
      case Gravite.info:
        return (Icons.info_outline, Couleurs.air);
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
                leading: Icon(Icons.check_circle, color: Couleurs.ok),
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

/// Humidité du sol : capteurs de la maquette comparés au satellite NASA SMAP.
class _CarteComparaison extends StatelessWidget {
  final ComparaisonHumidite comparaison;

  const _CarteComparaison({required this.comparaison});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = comparaison;
    final ecart = c.ecart;
    final maximum = <double>[c.capteur ?? 0.0, c.smap, 1.0].reduce((a, b) => a > b ? a : b) * 1.15;

    Widget barre(String libelle, double? valeur, Color couleur, String detail) {
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(libelle, style: theme.textTheme.bodyMedium)),
                Text(valeur == null ? '—' : '${valeur.toStringAsFixed(1)} %',
                    style: theme.textTheme.titleMedium?.copyWith(color: couleur, fontWeight: FontWeight.w600)),
              ],
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: valeur == null ? 0 : (valeur / maximum).clamp(0.0, 1.0),
                minHeight: 10,
                color: couleur,
                backgroundColor: couleur.withAlpha(35),
              ),
            ),
            const SizedBox(height: 2),
            Text(detail, style: theme.textTheme.bodySmall),
          ],
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Titre(
              icone: Icons.satellite_alt,
              texte: 'Humidité du sol : satellite / terrain',
              trailing: Chip(
                label: Text(c.sourceRetenue == 'capteur' ? 'Capteur retenu' : 'SMAP retenu'),
                visualDensity: VisualDensity.compact,
              ),
            ),
            barre(
              'Capteurs de la maquette',
              c.capteur,
              Couleurs.ok,
              c.ageMesureSecondes == null ? 'Aucune mesure' : 'Mesure locale, il y a ${c.ageMesureSecondes} s',
            ),
            barre(
              'NASA SMAP (maille de 9 km)',
              c.smap,
              Couleurs.eau,
              c.dateSmap == null ? 'Moyenne régionale' : 'Moyenne régionale du ${c.dateSmap}',
            ),
            if (ecart != null) ...[
              const SizedBox(height: 12),
              Text(
                'Écart : ${ecart.abs().toStringAsFixed(1)} points '
                '(${ecart >= 0 ? 'la parcelle est plus humide' : 'la parcelle est plus sèche'} que la moyenne régionale).',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 4),
              Text(
                'Le satellite donne une moyenne sur une large zone ; le capteur mesure la parcelle elle-même. '
                'Les décisions d\'irrigation utilisent la mesure locale quand elle est récente.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Rendement estimé, avec l'origine de chaque donnée utilisée par le modèle.
class _CarteRendement extends StatelessWidget {
  final Rendement rendement;

  const _CarteRendement({required this.rendement});

  static Color couleurSource(String source) {
    if (source.contains('capteur')) return Couleurs.ok;
    if (source.contains('nasa') || source == 'smap') return Couleurs.eau;
    if (source == 'soilgrids') return Couleurs.terre;
    return Colors.grey;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = rendement;
    final nbCapteurs = r.entrees.where((e) => e.vientDesCapteurs).length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Titre(icone: Icons.agriculture, texte: 'Rendement estimé${r.culture.isEmpty ? '' : ' – ${r.culture}'}'),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(r.rendementQHa.toStringAsFixed(1),
                    style: theme.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(width: 6),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('q/ha', style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            Text(
              'Entre ${r.basQHa.toStringAsFixed(1)} et ${r.hautQHa.toStringAsFixed(1)} q/ha · '
              'confiance ${(r.confiance * 100).round()} %',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Text('Données utilisées ($nbCapteurs venant des capteurs)', style: theme.textTheme.labelLarge),
            const SizedBox(height: 4),
            for (final e in r.entrees)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(child: Text(e.nom, style: theme.textTheme.bodyMedium)),
                    Text(
                      '${e.valeur.toStringAsFixed(e.valeur.abs() >= 100 ? 0 : 1)}${e.unite.isEmpty ? '' : ' ${e.unite}'}',
                      style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: couleurSource(e.source).withAlpha(40),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        e.libelleSource,
                        style: theme.textTheme.labelSmall?.copyWith(color: couleurSource(e.source)),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            Text(
              'Modèle Random Forest existant, alimenté par les capteurs quand ils sont disponibles '
              'et par les données NASA sinon.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
