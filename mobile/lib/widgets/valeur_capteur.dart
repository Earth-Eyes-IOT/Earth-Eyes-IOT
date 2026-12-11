import 'package:flutter/material.dart';

/// Une valeur de capteur avec son icône, son libellé et son unité.
class ValeurCapteur extends StatelessWidget {
  final IconData icone;
  final String libelle;
  final double? valeur;
  final String unite;
  final int decimales;

  const ValeurCapteur({
    super.key,
    required this.icone,
    required this.libelle,
    required this.valeur,
    required this.unite,
    this.decimales = 1,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final texte = valeur == null ? '—' : '${valeur!.toStringAsFixed(decimales)} $unite';
    return Row(
      children: [
        Icon(icone, size: 20, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(child: Text(libelle, style: theme.textTheme.bodyMedium)),
        Text(texte, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
      ],
    );
  }
}
