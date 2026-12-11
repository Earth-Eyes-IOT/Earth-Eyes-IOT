import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

import '../config.dart';
import '../models/chat.dart';
import '../models/mesure.dart';
import '../models/previsions.dart';
import '../models/reglages_irrigation.dart';
import 'api_service.dart';

/// Connexion au vrai serveur FastAPI (endpoints définis dans docs/contrats.md).
class HttpApiService implements ApiService {
  final http.Client _client = http.Client();
  WebSocketChannel? _canal;
  StreamController<Mesure>? _controleur;

  Uri _url(String chemin, [Map<String, String>? params]) =>
      Uri.parse('${Config.apiBaseUrl}$chemin').replace(queryParameters: params);

  void _verifier(http.Response r) {
    if (r.statusCode < 200 || r.statusCode >= 300) {
      throw Exception('Erreur serveur ${r.statusCode} : ${r.body}');
    }
  }

  @override
  Future<Map<String, Mesure>> dernieresMesures() async {
    final r = await _client.get(_url('/sensors/latest')).timeout(const Duration(seconds: 10));
    _verifier(r);
    final data = jsonDecode(r.body);
    // Accepte une liste de mesures ou un objet { "noeud1": {...}, ... }.
    final liste = data is List ? data : (data as Map<String, dynamic>).values.toList();
    final mesures = liste.map((e) => Mesure.fromJson(e as Map<String, dynamic>));
    return {for (final m in mesures) m.noeud: m};
  }

  @override
  Stream<Mesure> fluxDirect() {
    if (_controleur != null) return _controleur!.stream;
    _controleur = StreamController<Mesure>.broadcast();
    _connecterWebSocket();
    return _controleur!.stream;
  }

  void _connecterWebSocket() {
    _canal = WebSocketChannel.connect(Uri.parse(Config.wsUrl));
    _canal!.stream.listen(
      (message) {
        final json = jsonDecode(message as String) as Map<String, dynamic>;
        _controleur?.add(Mesure.fromJson(json));
      },
      onError: (Object e) => _controleur?.addError(e),
      onDone: () {
        // Reconnexion automatique après une coupure.
        if (_controleur != null && !_controleur!.isClosed) {
          Future.delayed(const Duration(seconds: 5), _connecterWebSocket);
        }
      },
    );
  }

  @override
  Future<List<Mesure>> historique(String noeud, {Duration periode = const Duration(hours: 24)}) async {
    final fin = DateTime.now().toUtc();
    final debut = fin.subtract(periode);
    final r = await _client.get(_url('/sensors/history', {
      'noeud': noeud,
      'debut': debut.toIso8601String(),
      'fin': fin.toIso8601String(),
    }));
    _verifier(r);
    final liste = jsonDecode(r.body) as List;
    return liste.map((e) => Mesure.fromJson(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<void> commanderPompe(bool marche) async {
    final r = await _client.post(
      _url('/pump'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'action': marche ? 'ON' : 'OFF'}),
    );
    _verifier(r);
  }

  @override
  Future<ReglagesIrrigation> lireReglages() async =>
      ReglagesIrrigation.fromJson(await _getJson('/settings/thresholds') as Map<String, dynamic>);

  @override
  Future<void> enregistrerReglages(ReglagesIrrigation reglages) async {
    final r = await _client.post(
      _url('/settings/thresholds'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(reglages.toJson()),
    );
    _verifier(r);
  }

  Future<dynamic> _getJson(String chemin) async {
    final r = await _client.get(_url(chemin)).timeout(const Duration(seconds: 15));
    _verifier(r);
    return jsonDecode(utf8.decode(r.bodyBytes));
  }

  @override
  Future<PrevisionIrrigation> previsionIrrigation() async =>
      PrevisionIrrigation.fromJson(await _getJson('/predictions/irrigation') as Map<String, dynamic>);

  @override
  Future<RisqueMaladie> risqueMaladie() async =>
      RisqueMaladie.fromJson(await _getJson('/disease-risk') as Map<String, dynamic>);

  @override
  Future<List<Anomalie>> anomalies() async {
    final liste = await _getJson('/anomalies') as List;
    return liste.map((e) => Anomalie.fromJson(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<ComparaisonHumidite> comparaisonHumidite() async =>
      ComparaisonHumidite.fromJson(await _getJson('/fusion/soil-moisture') as Map<String, dynamic>);

  @override
  Future<Rendement> rendement() async =>
      Rendement.fromJson(await _getJson('/predictions/yield') as Map<String, dynamic>);

  @override
  Future<ReponseAgent> envoyerQuestion(String question, List<MessageChat> historique) async {
    final r = await _client
        .post(
          _url('/chat'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'question': question,
            'history': historique.map((m) => m.versHistorique()).toList(),
            'context': {'parcelle': Config.parcelle, 'source': 'application_mobile'},
          }),
        )
        // L'agent appelle plusieurs outils : la réponse peut prendre du temps.
        .timeout(const Duration(seconds: 90));
    _verifier(r);
    return ReponseAgent.fromJson(jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>);
  }

  @override
  void fermer() {
    _controleur?.close();
    _controleur = null;
    _canal?.sink.close();
    _client.close();
  }
}
