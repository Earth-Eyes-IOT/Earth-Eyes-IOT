/// Configuration de l'application.
class Config {
  /// true : l'application utilise des données simulées (aucun serveur nécessaire).
  /// false : l'application se connecte au serveur FastAPI.
  static const bool donneesSimulees = true;

  /// Adresse du serveur FastAPI (PC portable sur le réseau de la maquette).
  static const String apiBaseUrl = 'http://192.168.1.20:8000';

  /// Adresse du WebSocket temps réel.
  static const String wsUrl = 'ws://192.168.1.20:8000/ws/live';

  /// Identifiant de la parcelle.
  static const String parcelle = 'p1';

  /// Un nœud est considéré hors ligne s'il n'a rien envoyé depuis ce délai.
  static const Duration delaiHorsLigne = Duration(seconds: 30);
}
