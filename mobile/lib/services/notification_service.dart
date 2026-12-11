import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../config.dart';
import '../models/mesure.dart';
import '../models/previsions.dart';
import 'api_service.dart';

/// Reçoit les messages Firebase quand l'application est fermée ou en arrière-plan.
/// Android affiche alors lui-même la notification.
@pragma('vm:entry-point')
Future<void> _messageEnArrierePlan(RemoteMessage message) async {
  await Firebase.initializeApp();
}

/// Notifications de l'application :
/// - **push Firebase** : alertes envoyées par le serveur sur le sujet `alertes-<parcelle>`,
///   reçues même quand l'application est fermée ;
/// - **locales** : alertes calculées par l'application à partir des mesures reçues
///   (fonctionnent aussi en mode simulation, sans serveur).
class NotificationService {
  static String get sujet => 'alertes-${Config.parcelle}';

  static const _canalId = 'alertes';
  static const _canalNom = 'Alertes de la parcelle';

  final _local = FlutterLocalNotificationsPlugin();
  final Map<String, DateTime> _dernieresAlertes = {};
  final Map<String, DateTime> _derniereMesureParNoeud = {};
  final List<StreamSubscription<dynamic>> _abonnements = [];
  final List<StreamSubscription<dynamic>> _surveillance = [];
  Timer? _verification;
  bool _pret = false;
  int _prochainId = 0;

  /// Les notifications ne sont actives que sur Android (pas dans Chrome ni dans les tests).
  static bool get disponible => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> initialiser() async {
    if (!disponible) return;

    await _local.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('@drawable/ic_notification')),
    );
    final android = _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await android?.createNotificationChannel(const AndroidNotificationChannel(
      _canalId,
      _canalNom,
      description: 'Cuve, sol trop sec, risque de maladies, anomalies, nœuds hors ligne',
      importance: Importance.high,
    ));
    await android?.requestNotificationsPermission();
    _pret = true;

    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(_messageEnArrierePlan);
      final fcm = FirebaseMessaging.instance;
      await fcm.requestPermission();
      // L'abonnement passe par le réseau : on ne l'attend pas indéfiniment.
      fcm.subscribeToTopic(sujet).timeout(const Duration(seconds: 20)).then(
            (_) => debugPrint('Abonné au sujet $sujet'),
            onError: (Object e) => debugPrint('Abonnement au sujet impossible : $e'),
          );
      // Application ouverte : Android n'affiche rien tout seul, on affiche une notification locale.
      _abonnements.add(FirebaseMessaging.onMessage.listen((message) {
        final n = message.notification;
        if (n != null) afficher(n.title ?? 'Earth-Eyes IoT', n.body ?? '');
      }));
    } catch (e) {
      // Sans google-services.json, seules les notifications locales fonctionnent.
      debugPrint('Firebase non disponible : $e');
    }
  }

  /// Affiche une notification. Avec une [cle], la même alerte n'est pas répétée avant [delai].
  Future<void> afficher(
    String titre,
    String texte, {
    String? cle,
    Duration delai = const Duration(minutes: 10),
  }) async {
    if (!_pret) return;
    if (cle != null) {
      final derniere = _dernieresAlertes[cle];
      if (derniere != null && DateTime.now().difference(derniere) < delai) return;
      _dernieresAlertes[cle] = DateTime.now();
    }
    await _local.show(
      id: _prochainId++,
      title: titre,
      body: texte,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _canalId,
          _canalNom,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@drawable/ic_notification',
          color: Color(0xFF2F5D3A),
        ),
      ),
    );
  }

  /// Surveille les mesures en direct et les prévisions, et déclenche les alertes locales.
  void surveiller(ApiService api) {
    if (!disponible) return;

    // Arrête la surveillance de l'ancienne connexion (après un changement de réglages).
    _arreterSurveillance();
    _surveillance.add(api.fluxDirect().listen(_verifierMesure, onError: (Object _) {}));

    _verification = Timer.periodic(const Duration(minutes: 1), (_) async {
      _verifierNoeudsHorsLigne();
      try {
        final risque = await api.risqueMaladie();
        if (risque.niveau == NiveauRisque.eleve) {
          afficher(
            'Risque de maladies élevé',
            risque.conseils.isNotEmpty ? risque.conseils.first : 'Consultez l\'onglet Prévisions.',
            cle: 'risque',
            delai: const Duration(hours: 1),
          );
        }
        final anomalies = await api.anomalies();
        for (final a in anomalies.where((a) => a.gravite == Gravite.critique)) {
          afficher('Anomalie critique : ${a.libelleType}', a.message, cle: 'anomalie-${a.id}', delai: const Duration(hours: 1));
        }
      } catch (_) {
        // Serveur injoignable : on réessaiera à la prochaine vérification.
      }
    });
  }

  void _verifierMesure(Mesure m) {
    _derniereMesureParNoeud[m.noeud] = m.timestamp;
    final cuve = m.niveauCuvePct;
    if (cuve != null && cuve <= 10) {
      afficher('Cuve presque vide', 'Niveau de la cuve : ${cuve.round()} %. Remplissez-la pour continuer l\'irrigation.',
          cle: 'cuve');
    }
    final sol = m.humiditeSolMoyenne;
    if (sol != null && sol < 15) {
      afficher('Sol très sec', 'Humidité du sol à ${sol.toStringAsFixed(0)} % sur ${m.noeud}.', cle: 'sec-${m.noeud}');
    }
  }

  void _verifierNoeudsHorsLigne() {
    final maintenant = DateTime.now();
    _derniereMesureParNoeud.forEach((noeud, derniere) {
      if (maintenant.difference(derniere) > Config.delaiHorsLigne * 2) {
        afficher('Nœud hors ligne', '$noeud n\'envoie plus de mesures depuis ${maintenant.difference(derniere).inMinutes} min.',
            cle: 'horsligne-$noeud', delai: const Duration(minutes: 30));
      }
    });
  }

  void _arreterSurveillance() {
    _verification?.cancel();
    _verification = null;
    for (final a in _surveillance) {
      a.cancel();
    }
    _surveillance.clear();
    _derniereMesureParNoeud.clear();
  }

  void fermer() {
    _arreterSurveillance();
    for (final a in _abonnements) {
      a.cancel();
    }
  }
}
