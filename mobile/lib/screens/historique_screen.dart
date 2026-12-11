import 'package:flutter/material.dart';

import '../models/mesure.dart';
import '../services/api_service.dart';
import '../widgets/graphique_mesure.dart';

/// Périodes proposées pour l'historique.
enum Periode {
  heure('1 h', Duration(hours: 1)),
  jour('24 h', Duration(hours: 24)),
  semaine('7 j', Duration(days: 7));

  final String libelle;
  final Duration duree;

  const Periode(this.libelle, this.duree);
}

/// Historique des mesures d'un nœud, sous forme de graphiques.
class HistoriqueScreen extends StatefulWidget {
  final ApiService api;
  final String noeud;
  final String nomNoeud;

  const HistoriqueScreen({super.key, required this.api, required this.noeud, required this.nomNoeud});

  @override
  State<HistoriqueScreen> createState() => _HistoriqueScreenState();
}

class _HistoriqueScreenState extends State<HistoriqueScreen> {
  Periode _periode = Periode.jour;
  late Future<List<Mesure>> _donnees;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  void _charger() {
    _donnees = widget.api.historique(widget.noeud, periode: _periode.duree);
  }

  List<PointMesure> _serie(List<Mesure> mesures, double? Function(Mesure) champ) {
    return [
      for (final m in mesures)
        if (champ(m) != null) PointMesure(m.timestamp, champ(m)!),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Historique – ${widget.nomNoeud}')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: SegmentedButton<Periode>(
              segments: [
                for (final p in Periode.values) ButtonSegment(value: p, label: Text(p.libelle)),
              ],
              selected: {_periode},
              onSelectionChanged: (choix) => setState(() {
                _periode = choix.first;
                _charger();
              }),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Mesure>>(
              future: _donnees,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Impossible de charger l\'historique'),
                        const SizedBox(height: 8),
                        OutlinedButton(onPressed: () => setState(_charger), child: const Text('Réessayer')),
                      ],
                    ),
                  );
                }
                final mesures = [...snapshot.data!]..sort((a, b) => a.timestamp.compareTo(b.timestamp));
                return RefreshIndicator(
                  onRefresh: () async {
                    setState(_charger);
                    await _donnees;
                  },
                  child: ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      GraphiqueMesure(
                        titre: 'Humidité du sol',
                        unite: '%',
                        couleur: Colors.brown,
                        points: _serie(mesures, (m) => m.humiditeSolMoyenne),
                      ),
                      GraphiqueMesure(
                        titre: 'Température de l\'air',
                        unite: '°C',
                        couleur: Colors.deepOrange,
                        points: _serie(mesures, (m) => m.temperatureAir),
                      ),
                      GraphiqueMesure(
                        titre: 'Humidité de l\'air',
                        unite: '%',
                        couleur: Colors.blue,
                        points: _serie(mesures, (m) => m.humiditeAir),
                      ),
                      if (mesures.any((m) => m.niveauCuvePct != null))
                        GraphiqueMesure(
                          titre: 'Niveau de la cuve',
                          unite: '%',
                          couleur: Colors.teal,
                          points: _serie(mesures, (m) => m.niveauCuvePct),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
