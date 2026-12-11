import '../config.dart';
import '../models/mesure.dart';
import '../models/reglages_irrigation.dart';
import 'http_api_service.dart';
import 'mock_api_service.dart';

/// Tout ce dont l'application a besoin côté serveur.
/// Deux implémentations : données simulées, ou vrai serveur FastAPI.
abstract class ApiService {
  /// Dernière mesure de chaque nœud (clé = identifiant du nœud).
  Future<Map<String, Mesure>> dernieresMesures();

  /// Mesures reçues en temps réel.
  Stream<Mesure> fluxDirect();

  /// Historique d'un nœud sur une période.
  Future<List<Mesure>> historique(String noeud, {Duration periode = const Duration(hours: 24)});

  /// Démarre ou arrête la pompe.
  Future<void> commanderPompe(bool marche);

  /// Envoie les réglages d'irrigation.
  Future<void> enregistrerReglages(ReglagesIrrigation reglages);

  void fermer();

  static ApiService creer() => Config.donneesSimulees ? MockApiService() : HttpApiService();
}
