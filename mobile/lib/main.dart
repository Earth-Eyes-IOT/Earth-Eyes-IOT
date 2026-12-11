import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'config.dart';
import 'screens/home_screen.dart';
import 'services/api_service.dart';
import 'services/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('fr_FR');
  await Config.charger();
  final api = ApiService.creer();
  final notifications = NotificationService();

  // L'interface s'affiche tout de suite ; les notifications s'initialisent ensuite,
  // pour ne jamais bloquer l'ouverture de l'application (réseau lent, Firebase absent…).
  runApp(EarthEyesApp(api: api, notifications: notifications));

  notifications.initialiser().then((_) => notifications.surveiller(api)).catchError((Object e) {
    debugPrint('Notifications désactivées : $e');
  });
}

class EarthEyesApp extends StatefulWidget {
  /// Connexion utilisée au démarrage (remplacée quand les réglages changent).
  final ApiService api;
  final NotificationService? notifications;

  const EarthEyesApp({super.key, required this.api, this.notifications});

  @override
  State<EarthEyesApp> createState() => _EarthEyesAppState();
}

class _EarthEyesAppState extends State<EarthEyesApp> {
  late ApiService _api = widget.api;

  /// Recrée la connexion (simulation ou serveur) après un changement de réglages.
  void _reconnecter() {
    setState(() => _api = ApiService.creer());
    widget.notifications?.surveiller(_api);
  }

  @override
  Widget build(BuildContext context) {
    const vert = Color(0xFF1F6F4A);
    return MaterialApp(
      title: 'Earth-Eyes IoT',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: vert),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: vert, brightness: Brightness.dark),
        useMaterial3: true,
      ),
      // La clé force la reconstruction de tous les écrans avec la nouvelle connexion ;
      // l'ancien HomeScreen ferme l'ancienne connexion en disparaissant.
      home: HomeScreen(key: ObjectKey(_api), api: _api, onReglagesModifies: _reconnecter),
    );
  }
}
