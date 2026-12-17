import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'config.dart';
import 'theme.dart';
import 'screens/connexion_screen.dart';
import 'screens/home_screen.dart';
import 'screens/verrou_screen.dart';
import 'services/api_service.dart';
import 'services/auth_service.dart';
import 'services/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('fr_FR');
  await Config.charger();
  // Firebase est nécessaire pour la connexion (lecture locale de google-services.json, rapide).
  await Firebase.initializeApp();
  final auth = FirebaseServiceAuth();
  final api = ApiService.creer();
  final notifications = NotificationService();

  // L'interface s'affiche tout de suite ; les notifications s'initialisent ensuite,
  // pour ne jamais bloquer l'ouverture de l'application (réseau lent…).
  runApp(EarthEyesApp(api: api, auth: auth, notifications: notifications));

  notifications.initialiser().then((_) => notifications.surveiller(api)).catchError((Object e) {
    debugPrint('Notifications désactivées : $e');
  });
}

class EarthEyesApp extends StatefulWidget {
  /// Connexion utilisée au démarrage (remplacée quand les réglages changent).
  final ApiService api;
  final ServiceAuth auth;
  final NotificationService? notifications;

  const EarthEyesApp({super.key, required this.api, required this.auth, this.notifications});

  @override
  State<EarthEyesApp> createState() => _EarthEyesAppState();
}

class _EarthEyesAppState extends State<EarthEyesApp> with WidgetsBindingObserver {
  late ApiService _api = widget.api;
  late Utilisateur? _utilisateur = widget.auth.utilisateur;

  /// Empreinte demandée à l'ouverture, et au retour après [_delaiVerrou] en arrière-plan.
  bool _verrouille = false;

  /// Faux tant que Firebase n'a pas indiqué si une session est déjà ouverte.
  bool _pret = false;
  static const _delaiVerrou = Duration(minutes: 2);
  DateTime? _misEnArrierePlan;
  final _navigateur = GlobalKey<NavigatorState>();
  StreamSubscription<Utilisateur?>? _abonnement;

  /// Vrai quand la connexion au serveur a été fermée (après une déconnexion).
  bool _apiFermee = false;

  @override
  void initState() {
    super.initState();
    ServiceAuth.actuel = widget.auth;
    WidgetsBinding.instance.addObserver(this);
    _abonnement = widget.auth.changements.listen((u) {
      if (!mounted) return;
      // Déconnexion : ferme les écrans ouverts (Réglages…) pour revenir à la connexion.
      if (u == null) _navigateur.currentState?.popUntil((route) => route.isFirst);
      setState(() {
        if (u == null && _utilisateur != null) _apiFermee = true;
        if (u != null && _apiFermee) {
          _api = ApiService.creer();
          _apiFermee = false;
          widget.notifications?.surveiller(_api);
        }
        if (!_pret) {
          // Ouverture de l'application avec une session déjà ouverte : empreinte demandée.
          _verrouille = Config.empreinte && u != null;
          _pret = true;
        } else if (u == null || _utilisateur == null) {
          // Juste après une connexion, pas besoin de l'empreinte.
          _verrouille = false;
        }
        _utilisateur = u;
      });
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState etat) {
    if (etat == AppLifecycleState.paused) {
      _misEnArrierePlan = DateTime.now();
    } else if (etat == AppLifecycleState.resumed) {
      final depuis = _misEnArrierePlan;
      _misEnArrierePlan = null;
      if (Config.empreinte && _utilisateur != null && depuis != null && DateTime.now().difference(depuis) > _delaiVerrou) {
        setState(() => _verrouille = true);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _abonnement?.cancel();
    super.dispose();
  }

  /// Recrée la connexion (simulation ou serveur) après un changement de réglages.
  void _reconnecter() {
    setState(() => _api = ApiService.creer());
    widget.notifications?.surveiller(_api);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Earth-Eyes IoT',
      navigatorKey: _navigateur,
      debugShowCheckedModeBanner: false,
      theme: themeClair(),
      darkTheme: themeSombre(),
      themeMode: Config.theme,
      // L'écran de verrouillage recouvre l'application sans la fermer.
      builder: (context, child) => Stack(
        children: [
          if (child != null) child,
          if (_verrouille && _utilisateur != null)
            VerrouScreen(
              onDeverrouille: () => setState(() => _verrouille = false),
              onDeconnexion: widget.auth.deconnexion,
            ),
        ],
      ),
      // Sans compte connecté, seul l'écran de connexion est accessible.
      // La clé force la reconstruction de tous les écrans avec la nouvelle connexion ;
      // l'ancien HomeScreen ferme l'ancienne connexion en disparaissant.
      home: !_pret
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : _utilisateur == null
          ? ConnexionScreen(auth: widget.auth)
          : HomeScreen(key: ObjectKey(_api), api: _api, onReglagesModifies: _reconnecter),
    );
  }
}
