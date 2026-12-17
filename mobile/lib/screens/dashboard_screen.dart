import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../config.dart';
import '../models/mesure.dart';
import '../models/parcelle.dart';
import '../models/previsions.dart';
import '../services/api_service.dart';
import '../theme.dart';
import '../widgets/aide.dart';
import '../widgets/carte_localisation.dart';
import '../widgets/carte_noeud.dart';
import '../widgets/jauge_circulaire.dart';
import 'historique_screen.dart';
import 'parcelle_screen.dart';
import 'reglages_screen.dart';

/// Écran principal « Ma parcelle » : jauges du nœud de la maquette, courbe des 24 h,
/// état des prévisions et des nœuds.
class DashboardScreen extends StatefulWidget {
  final ApiService api;
  final VoidCallback? onReglagesModifies;

  /// Ouvre un autre onglet (1 = Irrigation, 2 = Prévisions).
  final ValueChanged<int>? onOuvrirOnglet;

  /// Nœud de la maquette, affiché dans les jauges.
  final String noeudPrincipal;

  const DashboardScreen({
    super.key,
    required this.api,
    this.onReglagesModifies,
    this.onOuvrirOnglet,
    this.noeudPrincipal = 'noeud1',
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final Map<String, Mesure> _mesures = {};
  List<Mesure> _historique = [];
  PrevisionIrrigation? _prevision;
  RisqueMaladie? _risque;
  List<Anomalie>? _anomalies;
  Parcelle? _parcelle;
  StreamSubscription<Mesure>? _abonnement;
  Timer? _rafraichissement;
  String? _erreur;
  bool _chargement = true;
  final _cleNoeuds = GlobalKey();

  void _allerAuxNoeuds() {
    final ctx = _cleNoeuds.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
    }
  }

  @override
  void initState() {
    super.initState();
    _charger();
    _abonnement = widget.api.fluxDirect().listen(
      (m) => setState(() {
        _mesures[m.noeud] = m;
        _erreur = null;
      }),
      onError: (Object e) => setState(() => _erreur = 'Connexion temps réel perdue. Tirez vers le bas pour réessayer.'),
    );
    _rafraichissement = Timer.periodic(const Duration(seconds: 60), (_) => _chargerAnnexes());
  }

  Future<void> _charger() async {
    try {
      final mesures = await widget.api.dernieresMesures();
      if (!mounted) return;
      setState(() {
        _mesures
          ..clear()
          ..addAll(mesures);
        _erreur = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _erreur = 'Serveur injoignable. Vérifiez l\'adresse dans les Réglages.');
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
    await _chargerAnnexes();
  }

  /// Prévisions, risque, anomalies et historique : chacun indépendamment, sans bloquer l'écran.
  Future<void> _chargerAnnexes() async {
    Future<void> essayer(Future<void> Function() action) async {
      try {
        await action();
      } catch (_) {
        // La section concernée reste vide ; les autres s'affichent.
      }
    }

    await Future.wait([
      essayer(() async {
        final p = await widget.api.lireParcelle();
        if (mounted) setState(() => _parcelle = p);
      }),
      essayer(() async {
        final p = await widget.api.previsionIrrigation();
        if (mounted) setState(() => _prevision = p);
      }),
      essayer(() async {
        final r = await widget.api.risqueMaladie();
        if (mounted) setState(() => _risque = r);
      }),
      essayer(() async {
        final a = await widget.api.anomalies();
        if (mounted) setState(() => _anomalies = a);
      }),
      essayer(() async {
        final h = await widget.api.historique(widget.noeudPrincipal);
        if (mounted) setState(() => _historique = [...h]..sort((a, b) => a.timestamp.compareTo(b.timestamp)));
      }),
    ]);
  }

  @override
  void dispose() {
    _abonnement?.cancel();
    _rafraichissement?.cancel();
    super.dispose();
  }

  void _ouvrirReglages() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ReglagesScreen(onEnregistre: () => widget.onReglagesModifies?.call()),
    ));
  }

  Future<void> _modifierParcelle() async {
    final nouvelle = await Navigator.of(context).push<Parcelle>(MaterialPageRoute(
      builder: (_) => ParcelleScreen(api: widget.api, parcelle: _parcelle ?? const Parcelle()),
    ));
    if (nouvelle != null && mounted) setState(() => _parcelle = nouvelle);
  }

  void _ouvrirHistorique(String noeud) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => HistoriqueScreen(api: widget.api, noeud: noeud, nomNoeud: CarteNoeud.nomNoeud(noeud)),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final noeuds = _mesures.keys.toList()..sort();
    final enLigne = noeuds.where((n) => DateTime.now().difference(_mesures[n]!.timestamp) < Config.delaiHorsLigne).length;
    final principal = _mesures[widget.noeudPrincipal];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ma parcelle'),
        actions: [
          IconButton(
            tooltip: 'Comment ça marche ?',
            icon: const Icon(Icons.help_outline),
            onPressed: () => afficherCommentCaMarche(context),
          ),
          IconButton(
            tooltip: 'Réglages',
            icon: const Icon(Icons.settings_outlined),
            onPressed: _ouvrirReglages,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _charger,
        child: _chargement
            ? const Center(child: CircularProgressIndicator())
            // Page construite en entier pour que la pastille puisse faire défiler jusqu'aux nœuds.
            : SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (Config.donneesSimulees) ...[
                    _BandeauSimulation(onConnecter: _ouvrirReglages),
                    const SizedBox(height: 12),
                  ],
                  if (_parcelle != null) ...[
                    _CarteParcelle(parcelle: _parcelle!, onModifier: _modifierParcelle),
                    const SizedBox(height: 10),
                    if (_parcelle!.aPosition) ...[
                      FenetreLocalisation(
                        latitude: _parcelle!.latitude!,
                        longitude: _parcelle!.longitude!,
                        adresse: _parcelle!.adresse,
                        onModifier: _modifierParcelle,
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],
                  if (noeuds.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          _PastilleReseau(enLigne: enLigne, total: noeuds.length, onTap: _allerAuxNoeuds),
                          const Spacer(),
                          if (principal != null)
                            Text(
                              'Mesuré ${_depuis(principal.timestamp)}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                  if (_erreur != null) _Bandeau(texte: _erreur!),
                  if (principal == null && _erreur == null)
                    const _Bandeau(texte: 'Aucune mesure reçue du nœud de la maquette pour le moment.')
                  else if (principal != null) ...[
                    _CarteSol(
                      mesure: principal,
                      prevision: _prevision,
                      onArroser: () => widget.onOuvrirOnglet?.call(1),
                    ),
                    const SizedBox(height: 12),
                    _PetitesJauges(mesure: principal),
                  ],
                  const SizedBox(height: 12),
                  _CourbeSol(historique: _historique),
                  const SizedBox(height: 12),
                  _Pastilles(risque: _risque, anomalies: _anomalies, onOuvrir: () => widget.onOuvrirOnglet?.call(2)),
                  const SizedBox(height: 12),
                  _ListeNoeuds(key: _cleNoeuds, mesures: _mesures, onOuvrir: _ouvrirHistorique),
                ],
                ),
              ),
      ),
    );
  }
}

/// Résumé de la parcelle suivie : à quoi correspondent les mesures affichées.
class _CarteParcelle extends StatelessWidget {
  final Parcelle parcelle;
  final VoidCallback onModifier;

  const _CarteParcelle({required this.parcelle, required this.onModifier});

  static String _surface(double m2) => m2 >= 10000
      ? '${(m2 / 10000).toStringAsFixed(2).replaceAll('.', ',')} ha'
      : '${m2.round()} m²';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!parcelle.estComplete) {
      return Card(
        margin: EdgeInsets.zero,
        color: theme.colorScheme.primaryContainer,
        child: ListTile(
          leading: const Icon(Icons.edit_location_alt_outlined),
          title: const Text('Décrivez votre parcelle'),
          subtitle: const Text('Culture, surface et position'),
          trailing: const Icon(Icons.chevron_right),
          onTap: onModifier,
        ),
      );
    }
    final infos = <(IconData, String)>[
      (Icons.eco_outlined, parcelle.culture!),
      (Icons.square_foot, _surface(parcelle.surfaceIrrigueeM2!)),
      if (parcelle.typeSol != null) (Icons.landscape_outlined, parcelle.typeSol![0].toUpperCase() + parcelle.typeSol!.substring(1)),
    ];
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onModifier,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(parcelle.nom, style: theme.textTheme.titleMedium, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        for (final (icone, texte) in infos)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(icone, size: 16, color: Couleurs.olive),
                              const SizedBox(width: 4),
                              Text(texte, style: theme.textTheme.bodyMedium),
                            ],
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const Icon(Icons.edit_outlined, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

/// « à l'instant », « il y a 12 s », « il y a 3 min »…
String _depuis(DateTime instant) {
  final d = DateTime.now().difference(instant);
  if (d.inSeconds < 5) return 'à l\'instant';
  if (d.inMinutes < 1) return 'il y a ${d.inSeconds} s';
  if (d.inHours < 1) return 'il y a ${d.inMinutes} min';
  if (d.inDays < 1) return 'il y a ${d.inHours} h';
  return 'le ${DateFormat('dd/MM HH:mm', 'fr_FR').format(instant)}';
}

/// Bandeau bien visible : les valeurs affichées sont des exemples.
class _BandeauSimulation extends StatelessWidget {
  final VoidCallback onConnecter;

  const _BandeauSimulation({required this.onConnecter});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: Couleurs.attention.withAlpha(30),
        border: Border.all(color: Couleurs.attention.withAlpha(120)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.science_outlined, color: Couleurs.attention),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Données d\'exemple',
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800, color: Couleurs.attention)),
                Text('Pas reliées à de vrais capteurs', style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          TextButton(onPressed: onConnecter, child: const Text('Connecter')),
        ],
      ),
    );
  }
}

class _PastilleReseau extends StatelessWidget {
  final int enLigne;
  final int total;
  final VoidCallback onTap;

  const _PastilleReseau({required this.enLigne, required this.total, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final deconnectes = total - enLigne;
    final couleur = deconnectes == 0 ? Couleurs.ok : Couleurs.critique;
    final texte = deconnectes == 0
        ? '$enLigne capteur${enLigne > 1 ? 's' : ''} connecté${enLigne > 1 ? 's' : ''}'
        : '$deconnectes capteur${deconnectes > 1 ? 's' : ''} déconnecté${deconnectes > 1 ? 's' : ''}';
    return Tooltip(
      message: 'Voir l\'état de chaque nœud de capteurs',
      child: Material(
        color: couleur.withAlpha(28),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(deconnectes == 0 ? Icons.sensors : Icons.sensors_off, size: 16, color: couleur),
                  const SizedBox(width: 6),
                  Text(texte, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: couleur)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Bandeau extends StatelessWidget {
  final String texte;

  const _Bandeau({required this.texte});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.errorContainer,
      child: ListTile(leading: const Icon(Icons.wifi_off), title: Text(texte)),
    );
  }
}

/// Grande jauge d'humidité du sol, état et conseil d'arrosage.
class _CarteSol extends StatelessWidget {
  final Mesure mesure;
  final PrevisionIrrigation? prevision;
  final VoidCallback onArroser;

  const _CarteSol({required this.mesure, required this.prevision, required this.onArroser});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sombre = theme.brightness == Brightness.dark;
    final h = mesure.humiditeSolMoyenne;
    const seuilBas = Config.seuilBas;
    const seuilHaut = Config.seuilHaut;

    final String etat;
    final Color couleurEtat;
    if (h == null) {
      etat = 'Pas de mesure';
      couleurEtat = theme.colorScheme.onSurfaceVariant;
    } else if (h < seuilBas) {
      etat = 'Sol sec';
      couleurEtat = Couleurs.critique;
    } else if (h < seuilBas + 5) {
      etat = 'Proche du seuil';
      couleurEtat = Couleurs.attention;
    } else if (h > seuilHaut + 10) {
      etat = 'Sol très humide';
      couleurEtat = Couleurs.eau;
    } else {
      etat = 'Humidité correcte';
      couleurEtat = Couleurs.ok;
    }

    final String conseil;
    if (mesure.pompeEnMarche) {
      conseil = 'Irrigation en cours';
    } else if (prevision?.heureProchaineIrrigation != null) {
      final h = prevision!.heureProchaineIrrigation!;
      final maintenant = DateTime.now();
      final demain = h.day != maintenant.day || h.month != maintenant.month || h.year != maintenant.year;
      conseil = 'Arrosage conseillé vers ${demain ? 'demain ' : ''}${DateFormat.Hm('fr_FR').format(h)}';
    } else if (prevision != null) {
      conseil = 'Pas d\'arrosage nécessaire dans les 6 prochaines heures';
    } else {
      conseil = 'Prévision en cours de calcul';
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: sombre ? theme.colorScheme.surfaceContainerHigh : const Color(0xFFF7F3EE),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => afficherAide(
              context,
              icone: Icons.grass,
              titre: 'Humidité du sol',
              texte: 'L\'eau dans la terre, mesurée par le capteur planté dans la parcelle. '
                  'Sous ${seuilBas.round()} %, les plantes ont soif.',
            ),
            child: JaugeCirculaire(
            valeur: h,
            seuil: seuilBas,
            taille: 136,
            epaisseur: 14,
            couleur: Couleurs.terre,
            fond: Couleurs.terre.withAlpha(45),
            libelleAccessible: 'Humidité du sol ${h?.round() ?? 'inconnue'} %, seuil ${seuilBas.round()} %',
            centre: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(h == null ? '—' : '${h.round()} %',
                    style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800, height: 1)),
                const SizedBox(height: 4),
                Text('humidité du sol', style: theme.textTheme.labelSmall),
              ],
            ),
          ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(etat, style: theme.textTheme.titleSmall?.copyWith(color: couleurEtat, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(conseil, style: theme.textTheme.bodyMedium?.copyWith(height: 1.35)),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: onArroser,
                    icon: Icon(mesure.pompeEnMarche ? Icons.water_drop : Icons.water_drop_outlined, size: 18),
                    label: Text(mesure.pompeEnMarche ? 'Irrigation' : 'Arroser'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Cuve, température et humidité de l'air.
class _PetitesJauges extends StatelessWidget {
  final Mesure mesure;

  const _PetitesJauges({required this.mesure});

  @override
  Widget build(BuildContext context) {
    final cuve = mesure.niveauCuvePct;
    final temperature = mesure.temperatureAir;
    final humiditeAir = mesure.humiditeAir;
    return Row(
      children: [
        Expanded(
          child: _PetiteJauge(
            titre: 'Réserve d\'eau',
            aide: 'Eau qui reste dans la cuve d\'arrosage. À 10 %, il faut la remplir.',
            icone: Icons.water,
            valeur: cuve,
            texte: cuve == null ? '—' : '${cuve.round()}%',
            couleur: cuve != null && cuve <= 10 ? Couleurs.critique : Couleurs.eau,
            libelle: 'Niveau de la cuve ${cuve?.round() ?? 'inconnu'} %',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _PetiteJauge(
            titre: 'Température',
            aide: 'Température de l\'air autour des plantes.',
            icone: Icons.thermostat,
            valeur: temperature,
            max: 45,
            texte: temperature == null ? '—' : '${temperature.round()}°',
            couleur: Couleurs.air,
            libelle: 'Température de l\'air ${temperature?.toStringAsFixed(1) ?? 'inconnue'} degrés',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _PetiteJauge(
            titre: 'Humidité air',
            aide: 'Humidité de l\'air. Au-dessus de 85 %, les maladies des feuilles se développent plus facilement.',
            icone: Icons.cloud_outlined,
            valeur: humiditeAir,
            texte: humiditeAir == null ? '—' : '${humiditeAir.round()}%',
            couleur: humiditeAir != null && humiditeAir > 85 ? Couleurs.attention : Couleurs.air,
            libelle: 'Humidité de l\'air ${humiditeAir?.round() ?? 'inconnue'} %',
          ),
        ),
      ],
    );
  }
}

class _PetiteJauge extends StatelessWidget {
  final String titre;
  final String aide;
  final IconData icone;
  final double? valeur;
  final double max;
  final String texte;
  final Color couleur;
  final String libelle;

  const _PetiteJauge({
    required this.titre,
    required this.aide,
    required this.icone,
    required this.valeur,
    this.max = 100,
    required this.texte,
    required this.couleur,
    required this.libelle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => afficherAide(context, icone: icone, titre: titre, texte: aide),
        child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        child: Column(
          children: [
            JaugeCirculaire(
              valeur: valeur,
              max: max,
              taille: 72,
              epaisseur: 8,
              couleur: couleur,
              fond: couleur.withAlpha(40),
              libelleAccessible: libelle,
              centre: Text(texte, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 6),
            Text(titre, style: theme.textTheme.labelLarge, textAlign: TextAlign.center),
          ],
        ),
      ),
      ),
    );
  }
}

/// Courbe de l'humidité du sol sur 24 h, avec la ligne du seuil.
class _CourbeSol extends StatelessWidget {
  final List<Mesure> historique;

  const _CourbeSol({required this.historique});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final points = [
      for (final m in historique)
        if (m.humiditeSolMoyenne != null) (m.timestamp, m.humiditeSolMoyenne!),
    ];

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('Humidité du sol, 24 h', style: theme.textTheme.titleMedium)),
                Text('seuil ${Config.seuilBas.round()} %', style: theme.textTheme.bodySmall),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 110,
              child: points.length < 2
                  ? Center(child: Text('Pas encore assez de mesures', style: theme.textTheme.bodySmall))
                  : LineChart(
                      LineChartData(
                        minY: 0,
                        maxY: 100,
                        gridData: const FlGridData(show: false),
                        borderData: FlBorderData(show: false),
                        titlesData: const FlTitlesData(show: false),
                        lineTouchData: const LineTouchData(enabled: false),
                        extraLinesData: ExtraLinesData(horizontalLines: [
                          HorizontalLine(
                            y: Config.seuilBas,
                            color: Couleurs.attention,
                            strokeWidth: 1,
                            dashArray: [4, 4],
                          ),
                        ]),
                        lineBarsData: [
                          LineChartBarData(
                            spots: [
                              for (final p in points)
                                FlSpot(p.$1.difference(points.first.$1).inMinutes.toDouble(), p.$2),
                            ],
                            isCurved: true,
                            preventCurveOverShooting: true,
                            color: Couleurs.terre,
                            barWidth: 3,
                            dotData: const FlDotData(show: false),
                            belowBarData: BarAreaData(show: true, color: Couleurs.terre.withAlpha(25)),
                          ),
                        ],
                      ),
                    ),
            ),
            if (points.length >= 2) ...[
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(DateFormat('dd/MM HH:mm', 'fr_FR').format(points.first.$1), style: theme.textTheme.bodySmall),
                  Text('maintenant', style: theme.textTheme.bodySmall),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Résumé du risque de maladies et des anomalies ; un toucher ouvre l'onglet Prévisions.
class _Pastilles extends StatelessWidget {
  final RisqueMaladie? risque;
  final List<Anomalie>? anomalies;
  final VoidCallback onOuvrir;

  const _Pastilles({required this.risque, required this.anomalies, required this.onOuvrir});

  @override
  Widget build(BuildContext context) {
    final r = risque;
    final a = anomalies;
    final couleurRisque = switch (r?.niveau) {
      NiveauRisque.eleve => Couleurs.critique,
      NiveauRisque.moyen => Couleurs.attention,
      NiveauRisque.faible => Couleurs.ok,
      null => Colors.grey,
    };
    final nbAnomalies = a?.length ?? 0;
    final critiques = a?.where((x) => x.gravite == Gravite.critique).length ?? 0;
    final couleurAnomalies = critiques > 0 ? Couleurs.critique : (nbAnomalies > 0 ? Couleurs.attention : Couleurs.ok);

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _Pastille(
          texte: r == null ? 'Risque de maladies…' : 'Risque de maladies : ${r.niveau.libelle.toLowerCase()}',
          couleur: couleurRisque,
          onTap: onOuvrir,
        ),
        _Pastille(
          texte: a == null
              ? 'Anomalies…'
              : (nbAnomalies == 0 ? 'Aucune anomalie' : '$nbAnomalies anomalie${nbAnomalies > 1 ? 's' : ''}'),
          couleur: couleurAnomalies,
          onTap: onOuvrir,
        ),
      ],
    );
  }
}

class _Pastille extends StatelessWidget {
  final String texte;
  final Color couleur;
  final VoidCallback onTap;

  const _Pastille({required this.texte, required this.couleur, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: couleur.withAlpha(30),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(texte, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: couleur)),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right, size: 16, color: couleur),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Liste compacte des nœuds ; un toucher ouvre l'historique.
class _ListeNoeuds extends StatelessWidget {
  final Map<String, Mesure> mesures;
  final ValueChanged<String> onOuvrir;

  const _ListeNoeuds({super.key, required this.mesures, required this.onOuvrir});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final noeuds = mesures.keys.toList()..sort();
    if (noeuds.isEmpty) return const SizedBox.shrink();

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Nœuds de capteurs', style: theme.textTheme.titleMedium),
                const SizedBox(height: 2),
                Text('Chaque nœud envoie ses mesures toutes les quelques secondes. '
                    'Il passe hors ligne s\'il n\'envoie plus rien pendant 30 s.',
                    style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          for (final n in noeuds)
            Builder(builder: (context) {
              final m = mesures[n]!;
              final enLigne = DateTime.now().difference(m.timestamp) < Config.delaiHorsLigne;
              final sol = m.humiditeSolMoyenne;
              return ListTile(
                onTap: () => onOuvrir(n),
                leading: Icon(Icons.circle, size: 12, color: enLigne ? Couleurs.ok : Couleurs.critique),
                minLeadingWidth: 12,
                title: Text(CarteNoeud.nomNoeud(n), style: theme.textTheme.titleSmall),
                subtitle: Text(enLigne
                    ? 'Sol ${sol?.toStringAsFixed(0) ?? '—'} % · air ${m.temperatureAir?.toStringAsFixed(1) ?? '—'} °C'
                    : 'Hors ligne depuis ${DateFormat.Hm('fr_FR').format(m.timestamp)}'),
                trailing: const Icon(Icons.show_chart),
              );
            }),
        ],
      ),
    );
  }
}
