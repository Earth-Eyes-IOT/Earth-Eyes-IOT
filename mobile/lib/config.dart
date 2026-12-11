import 'package:shared_preferences/shared_preferences.dart';

/// Configuration de l'application, modifiable dans l'écran Réglages et conservée sur le téléphone.
class Config {
  static const _cleSimulation = 'donnees_simulees';
  static const _cleServeur = 'adresse_serveur';

  /// Adresse par défaut du serveur FastAPI (PC portable sur le réseau de la maquette).
  static const String adresseParDefaut = 'http://192.168.1.20:8000';

  /// true : l'application utilise des données simulées (aucun serveur nécessaire).
  /// false : l'application se connecte au serveur FastAPI.
  static bool donneesSimulees = true;

  /// Adresse du serveur FastAPI.
  static String apiBaseUrl = adresseParDefaut;

  /// Adresse du WebSocket temps réel, déduite de celle du serveur (http → ws, https → wss).
  static String get wsUrl => '${apiBaseUrl.replaceFirst(RegExp(r'^http'), 'ws')}/ws/live';

  /// Identifiant de la parcelle.
  static const String parcelle = 'p1';

  /// Un nœud est considéré hors ligne s'il n'a rien envoyé depuis ce délai.
  static const Duration delaiHorsLigne = Duration(seconds: 30);

  /// Nettoie une adresse saisie : ajoute http:// si besoin, retire la barre finale.
  static String normaliserAdresse(String adresse) {
    var a = adresse.trim();
    if (a.isEmpty) return adresseParDefaut;
    if (!a.startsWith('http://') && !a.startsWith('https://')) a = 'http://$a';
    while (a.endsWith('/')) {
      a = a.substring(0, a.length - 1);
    }
    return a;
  }

  /// Charge les réglages enregistrés sur le téléphone.
  static Future<void> charger() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      donneesSimulees = prefs.getBool(_cleSimulation) ?? donneesSimulees;
      apiBaseUrl = prefs.getString(_cleServeur) ?? apiBaseUrl;
    } catch (_) {
      // Réglages indisponibles : on garde les valeurs par défaut.
    }
  }

  /// Applique et enregistre de nouveaux réglages.
  static Future<void> enregistrer({required bool simulation, required String adresse}) async {
    donneesSimulees = simulation;
    apiBaseUrl = normaliserAdresse(adresse);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_cleSimulation, donneesSimulees);
    await prefs.setString(_cleServeur, apiBaseUrl);
  }
}
