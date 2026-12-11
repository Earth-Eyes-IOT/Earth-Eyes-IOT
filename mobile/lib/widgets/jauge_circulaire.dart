import 'dart:math';

import 'package:flutter/material.dart';

/// Jauge circulaire : un anneau rempli selon [valeur] entre [min] et [max],
/// avec un repère optionnel pour un seuil, et un contenu au centre.
class JaugeCirculaire extends StatelessWidget {
  final double? valeur;
  final double min;
  final double max;
  final double? seuil;
  final double taille;
  final double epaisseur;
  final Color couleur;
  final Color fond;
  final Color couleurSeuil;
  final Widget centre;
  final String libelleAccessible;

  const JaugeCirculaire({
    super.key,
    required this.valeur,
    this.min = 0,
    this.max = 100,
    this.seuil,
    required this.taille,
    required this.epaisseur,
    required this.couleur,
    required this.fond,
    this.couleurSeuil = const Color(0xFFB7791F),
    required this.centre,
    required this.libelleAccessible,
  });

  @override
  Widget build(BuildContext context) {
    double fraction(double v) => ((v - min) / (max - min)).clamp(0.0, 1.0);
    return Semantics(
      label: libelleAccessible,
      child: SizedBox(
        width: taille,
        height: taille,
        child: Stack(
          alignment: Alignment.center,
          children: [
            CustomPaint(
              size: Size.square(taille),
              painter: _Anneau(
                fraction: valeur == null ? 0 : fraction(valeur!),
                seuil: seuil == null ? null : fraction(seuil!),
                epaisseur: epaisseur,
                couleur: couleur,
                fond: fond,
                couleurSeuil: couleurSeuil,
              ),
            ),
            ExcludeSemantics(child: centre),
          ],
        ),
      ),
    );
  }
}

class _Anneau extends CustomPainter {
  final double fraction;
  final double? seuil;
  final double epaisseur;
  final Color couleur;
  final Color fond;
  final Color couleurSeuil;

  _Anneau({
    required this.fraction,
    required this.seuil,
    required this.epaisseur,
    required this.couleur,
    required this.fond,
    required this.couleurSeuil,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final rayon = (size.width - epaisseur) / 2;
    final rect = Rect.fromCircle(center: centre, radius: rayon);

    canvas.drawCircle(
      centre,
      rayon,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = epaisseur
        ..color = fond,
    );
    if (fraction > 0) {
      canvas.drawArc(
        rect,
        -pi / 2,
        2 * pi * fraction,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = epaisseur
          ..strokeCap = StrokeCap.round
          ..color = couleur,
      );
    }
    if (seuil != null) {
      final angle = -pi / 2 + 2 * pi * seuil!;
      final interieur = centre + Offset(cos(angle), sin(angle)) * (rayon - epaisseur / 2 - 2);
      final exterieur = centre + Offset(cos(angle), sin(angle)) * (rayon + epaisseur / 2 + 2);
      canvas.drawLine(
        interieur,
        exterieur,
        Paint()
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..color = couleurSeuil,
      );
    }
  }

  @override
  bool shouldRepaint(_Anneau ancien) =>
      ancien.fraction != fraction || ancien.seuil != seuil || ancien.couleur != couleur || ancien.fond != fond;
}
