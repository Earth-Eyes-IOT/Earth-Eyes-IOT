import 'dart:async';

import 'package:flutter/material.dart';

import '../config.dart';
import '../models/mesure.dart';
import '../services/api_service.dart';
import '../widgets/carte_noeud.dart';
import 'historique_screen.dart';
import 'reglages_screen.dart';

/// Tableau de bord : mesures en direct de chaque nœud.
class DashboardScreen extends StatefulWidget {
  final ApiService api;
  final VoidCallback? onReglagesModifies;

  const DashboardScreen({super.key, required this.api, this.onReglagesModifies});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final Map<String, Mesure> _mesures = {};
  StreamSubscription<Mesure>? _abonnement;
  Timer? _rafraichissement;
  String? _erreur;
  bool _chargement = true;

  @override
  void initState() {
    super.initState();
    _charger();
    _abonnement = widget.api.fluxDirect().listen(
      (m) => setState(() {
        _mesures[m.noeud] = m;
        _erreur = null;
      }),
      onError: (Object e) => setState(() => _erreur = 'Connexion temps réel perdue'),
    );
    // Redessine régulièrement pour mettre à jour l'état « en ligne / hors ligne ».
    _rafraichissement = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) setState(() {});
    });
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
        _chargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erreur = 'Impossible de joindre le serveur';
        _chargement = false;
      });
    }
  }

  @override
  void dispose() {
    _abonnement?.cancel();
    _rafraichissement?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final noeuds = _mesures.keys.toList()..sort();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Capteurs en direct'),
        actions: [
          if (Config.donneesSimulees)
            const Padding(
              padding: EdgeInsets.only(right: 4),
              child: Chip(label: Text('Simulation')),
            ),
          IconButton(
            tooltip: 'Réglages',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => ReglagesScreen(onEnregistre: () => widget.onReglagesModifies?.call()),
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _charger,
        child: _chargement
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  if (_erreur != null)
                    Card(
                      color: Theme.of(context).colorScheme.errorContainer,
                      child: ListTile(leading: const Icon(Icons.wifi_off), title: Text(_erreur!)),
                    ),
                  if (noeuds.isEmpty && _erreur == null)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: Text('Aucune mesure reçue pour le moment.')),
                    ),
                  for (final n in noeuds)
                    CarteNoeud(
                      mesure: _mesures[n]!,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => HistoriqueScreen(
                            api: widget.api,
                            noeud: n,
                            nomNoeud: CarteNoeud.nomNoeud(n),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
