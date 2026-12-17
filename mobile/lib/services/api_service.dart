import '../config.dart';
import '../models/chat.dart';
import '../models/mesure.dart';
import '../models/parcelle.dart';
import '../models/previsions.dart';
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

  /// Réglages d'irrigation enregistrés sur le serveur.
  Future<ReglagesIrrigation> lireReglages();

  /// Envoie les réglages d'irrigation.
  Future<void> enregistrerReglages(ReglagesIrrigation reglages);

  /// Prévision d'humidité du sol et recommandation d'irrigation (modèle 1).
  Future<PrevisionIrrigation> previsionIrrigation();

  /// Risque de maladies fongiques (modèle 2).
  Future<RisqueMaladie> risqueMaladie();

  /// Anomalies détectées par la passerelle (modèle 3).
  Future<List<Anomalie>> anomalies();

  /// Humidité du sol : capteurs comparés au satellite NASA SMAP.
  Future<ComparaisonHumidite> comparaisonHumidite();

  /// Rendement estimé (modèle existant alimenté par la fusion).
  Future<Rendement> rendement();

  /// Envoie une question à l'agent IA, avec l'historique de la conversation.
  /// [image] : photo de plante à analyser (maladies). [audio] : message vocal.
  Future<ReponseAgent> envoyerQuestion(
    String question,
    List<MessageChat> historique, {
    PieceJointe? image,
    PieceJointe? audio,
  });

  /// Description de la parcelle (nom, culture, surfaces, position GPS).
  Future<Parcelle> lireParcelle();

  /// Enregistre la description de la parcelle sur le serveur.
  Future<void> enregistrerParcelle(Parcelle parcelle);

  void fermer();

  static ApiService creer() => Config.donneesSimulees ? MockApiService() : HttpApiService();
}
