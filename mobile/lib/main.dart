import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'screens/home_screen.dart';
import 'services/api_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('fr_FR');
  runApp(EarthEyesApp(api: ApiService.creer()));
}

class EarthEyesApp extends StatelessWidget {
  final ApiService api;

  const EarthEyesApp({super.key, required this.api});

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
      home: HomeScreen(api: api),
    );
  }
}
