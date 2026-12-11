import 'dart:async';
import 'dart:math';

import '../config.dart';
import '../models/mesure.dart';
import '../models/reglages_irrigation.dart';
import 'api_service.dart';

/// Données simulées : permet de développer l'application sans serveur ni capteurs.
/// Le sol sèche lentement ; quand la pompe tourne, il s'humidifie et la cuve se vide.
class MockApiService implements ApiService {
  final _aleatoire = Random();
  final _controleur = StreamController<Mesure>.broadcast();
  final Map<String, Mesure> _dernieres = {};
  Timer? _minuteur;
  bool _pompe = false;
  ReglagesIrrigation _reglages = const ReglagesIrrigation();

  final Map<String, double> _sol = {'noeud1': 42, 'noeud2': 35, 'noeud3': 50};
  double _cuve = 80;

  MockApiService() {
    for (final noeud in _sol.keys) {
      _dernieres[noeud] = _genererMesure(noeud);
    }
    _minuteur = Timer.periodic(const Duration(seconds: 3), (_) => _tick());
  }

  double _bruit(double amplitude) => (_aleatoire.nextDouble() - 0.5) * 2 * amplitude;

  void _tick() {
    for (final noeud in _sol.keys) {
      var h = _sol[noeud]!;
      h += _pompe && noeud == 'noeud1' ? 2.5 : -0.4 + _bruit(0.2);
      _sol[noeud] = h.clamp(5.0, 95.0);
    }
    if (_pompe) _cuve = (_cuve - 1.5).clamp(0.0, 100.0);
    if (_reglages.modeAutomatique) {
      final h = _sol['noeud1']!;
      if (!_pompe && h < _reglages.seuilBas && _cuve > 5) _pompe = true;
      if (_pompe && (h > _reglages.seuilHaut || _cuve <= 5)) _pompe = false;
    }
    for (final noeud in _sol.keys) {
      final m = _genererMesure(noeud);
      _dernieres[noeud] = m;
      _controleur.add(m);
    }
  }

  Mesure _genererMesure(String noeud, {DateTime? instant}) {
    final h = _sol[noeud]!;
    return Mesure(
      noeud: noeud,
      parcelle: Config.parcelle,
      humiditeSol1: double.parse((h + _bruit(1)).toStringAsFixed(1)),
      humiditeSol2: double.parse((h + 4 + _bruit(1)).toStringAsFixed(1)),
      temperatureAir: double.parse((23 + _bruit(1.5)).toStringAsFixed(1)),
      humiditeAir: double.parse((55 + _bruit(5)).toStringAsFixed(0)),
      pluie: 0,
      niveauCuvePct: noeud == 'noeud1' ? double.parse(_cuve.toStringAsFixed(0)) : null,
      pompe: noeud == 'noeud1' && _pompe ? 'ON' : 'OFF',
      timestamp: instant ?? DateTime.now(),
    );
  }

  @override
  Future<Map<String, Mesure>> dernieresMesures() async => Map.of(_dernieres);

  @override
  Stream<Mesure> fluxDirect() => _controleur.stream;

  @override
  Future<List<Mesure>> historique(String noeud, {Duration periode = const Duration(hours: 24)}) async {
    final maintenant = DateTime.now();
    const points = 48;
    final pas = periode ~/ points;
    final base = _sol[noeud] ?? 40;
    return List.generate(points, (i) {
      final instant = maintenant.subtract(pas * (points - i));
      final h = base + 15 * sin(i / 6) + _bruit(2);
      return Mesure(
        noeud: noeud,
        parcelle: Config.parcelle,
        humiditeSol1: h,
        humiditeSol2: h + 4 + _bruit(1),
        temperatureAir: 20 + 5 * sin(i / 8) + _bruit(0.5),
        humiditeAir: 55 + 10 * cos(i / 8) + _bruit(2),
        niveauCuvePct: noeud == 'noeud1' ? 100 - i * 1.2 : null,
        timestamp: instant,
      );
    });
  }

  @override
  Future<void> commanderPompe(bool marche) async {
    if (marche && _cuve <= 5) {
      throw Exception('Cuve vide : la pompe ne peut pas démarrer.');
    }
    _pompe = marche;
    _tick();
  }

  @override
  Future<void> enregistrerReglages(ReglagesIrrigation reglages) async {
    _reglages = reglages;
  }

  @override
  void fermer() {
    _minuteur?.cancel();
    _controleur.close();
  }
}
