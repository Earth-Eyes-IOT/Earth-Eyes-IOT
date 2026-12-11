import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Un point de mesure dans le temps.
class PointMesure {
  final DateTime instant;
  final double valeur;

  const PointMesure(this.instant, this.valeur);
}

/// Graphique en courbe d'une grandeur mesurée sur une période.
class GraphiqueMesure extends StatelessWidget {
  final String titre;
  final String unite;
  final List<PointMesure> points;
  final Color couleur;

  const GraphiqueMesure({
    super.key,
    required this.titre,
    required this.unite,
    required this.points,
    required this.couleur,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (points.length < 2) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text('$titre : pas assez de données', style: theme.textTheme.bodyMedium),
        ),
      );
    }

    final debut = points.first.instant;
    final fin = points.last.instant;
    final dureeMinutes = fin.difference(debut).inMinutes.toDouble();
    final formatHeure = dureeMinutes > 2 * 24 * 60 ? DateFormat('dd/MM', 'fr_FR') : DateFormat.Hm('fr_FR');

    double x(DateTime t) => t.difference(debut).inSeconds / 60;

    final valeurs = points.map((p) => p.valeur);
    final min = valeurs.reduce((a, b) => a < b ? a : b);
    final max = valeurs.reduce((a, b) => a > b ? a : b);
    final marge = (max - min) < 1 ? 1.0 : (max - min) * 0.15;
    final derniere = points.last.valeur;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Row(
                children: [
                  Expanded(child: Text(titre, style: theme.textTheme.titleMedium)),
                  Text('${derniere.toStringAsFixed(1)} $unite',
                      style: theme.textTheme.titleMedium?.copyWith(color: couleur, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 12),
              child: Text(
                'Min ${min.toStringAsFixed(1)} $unite · Max ${max.toStringAsFixed(1)} $unite',
                style: theme.textTheme.bodySmall,
              ),
            ),
            SizedBox(
              height: 180,
              child: LineChart(
                LineChartData(
                  minX: 0,
                  maxX: dureeMinutes <= 0 ? 1 : dureeMinutes,
                  minY: min - marge,
                  maxY: max + marge,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) =>
                        FlLine(color: theme.colorScheme.outlineVariant, strokeWidth: 0.5),
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 36,
                        getTitlesWidget: (valeur, meta) {
                          if (valeur == meta.min || valeur == meta.max) return const SizedBox.shrink();
                          return Text(valeur.toStringAsFixed(0), style: theme.textTheme.labelSmall);
                        },
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 24,
                        interval: dureeMinutes <= 0 ? 1 : dureeMinutes / 4,
                        getTitlesWidget: (valeur, meta) {
                          final instant = debut.add(Duration(seconds: (valeur * 60).round()));
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(formatHeure.format(instant), style: theme.textTheme.labelSmall),
                          );
                        },
                      ),
                    ),
                  ),
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipItems: (spots) => spots.map((s) {
                        final instant = debut.add(Duration(seconds: (s.x * 60).round()));
                        return LineTooltipItem(
                          '${s.y.toStringAsFixed(1)} $unite\n${DateFormat('dd/MM HH:mm', 'fr_FR').format(instant)}',
                          const TextStyle(color: Colors.white, fontSize: 12),
                        );
                      }).toList(),
                    ),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: [for (final p in points) FlSpot(x(p.instant), p.valeur)],
                      isCurved: true,
                      preventCurveOverShooting: true,
                      color: couleur,
                      barWidth: 2.5,
                      dotData: const FlDotData(show: false),
                      belowBarData: BarAreaData(show: true, color: couleur.withAlpha(30)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
