import 'package:flutter/material.dart';

/// Écran temporaire pour les fonctionnalités pas encore développées.
class AVenirScreen extends StatelessWidget {
  final String titre;
  final String description;
  final IconData icone;

  const AVenirScreen({super.key, required this.titre, required this.description, required this.icone});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(titre)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icone, size: 64, color: theme.colorScheme.primary),
              const SizedBox(height: 16),
              Text(description, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 8),
              Text('En cours de développement', style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}
