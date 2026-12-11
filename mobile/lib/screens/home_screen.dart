import 'package:flutter/material.dart';

import '../services/api_service.dart';
import 'a_venir_screen.dart';
import 'dashboard_screen.dart';
import 'irrigation_screen.dart';

/// Écran principal avec la barre de navigation du bas.
class HomeScreen extends StatefulWidget {
  final ApiService api;

  const HomeScreen({super.key, required this.api});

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
      DashboardScreen(api: widget.api),
      IrrigationScreen(api: widget.api),
      const AVenirScreen(
        titre: 'Prévisions et alertes',
        description: 'Prévision d\'irrigation, risque de maladies et anomalies détectées.',
        icone: Icons.insights,
      ),
      const AVenirScreen(
        titre: 'Assistant',
        description: 'Discussion avec l\'agent IA de la parcelle.',
        icone: Icons.chat_bubble_outline,
      ),
    ];

    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Capteurs'),
          NavigationDestination(icon: Icon(Icons.water_drop_outlined), selectedIcon: Icon(Icons.water_drop), label: 'Irrigation'),
          NavigationDestination(icon: Icon(Icons.insights_outlined), selectedIcon: Icon(Icons.insights), label: 'Prévisions'),
          NavigationDestination(icon: Icon(Icons.chat_bubble_outline), selectedIcon: Icon(Icons.chat_bubble), label: 'Assistant'),
        ],
      ),
    );
  }
}
