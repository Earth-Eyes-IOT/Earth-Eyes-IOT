import 'package:flutter/material.dart';

import '../services/api_service.dart';
import 'assistant_screen.dart';
import 'dashboard_screen.dart';
import 'irrigation_screen.dart';
import 'previsions_screen.dart';

/// Écran principal avec la barre de navigation du bas.
class HomeScreen extends StatefulWidget {
  final ApiService api;

  /// Appelé quand les réglages (simulation, adresse du serveur) ont changé.
  final VoidCallback? onReglagesModifies;

  const HomeScreen({super.key, required this.api, this.onReglagesModifies});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  @override
  void dispose() {
    widget.api.fermer();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardScreen(
        api: widget.api,
        onReglagesModifies: widget.onReglagesModifies,
        onOuvrirOnglet: (i) => setState(() => _index = i),
      ),
      IrrigationScreen(api: widget.api),
      PrevisionsScreen(api: widget.api),
      AssistantScreen(api: widget.api),
    ];

    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Parcelle'),
          NavigationDestination(icon: Icon(Icons.water_drop_outlined), selectedIcon: Icon(Icons.water_drop), label: 'Irrigation'),
          NavigationDestination(icon: Icon(Icons.insights_outlined), selectedIcon: Icon(Icons.insights), label: 'Prévisions'),
          NavigationDestination(icon: Icon(Icons.chat_bubble_outline), selectedIcon: Icon(Icons.chat_bubble), label: 'Assistant'),
        ],
      ),
    );
  }
}
