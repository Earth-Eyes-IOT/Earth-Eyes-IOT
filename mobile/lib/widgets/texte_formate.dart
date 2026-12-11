import 'package:flutter/material.dart';

/// Affiche le texte de l'agent avec la mise en forme simple qu'il utilise :
/// **gras**, listes commençant par « - » ou « • », et paragraphes.
class TexteFormate extends StatelessWidget {
  final String texte;
  final TextStyle? style;

  const TexteFormate(this.texte, {super.key, this.style});

  static List<TextSpan> _spans(String ligne, TextStyle base) {
    final spans = <TextSpan>[];
    final morceaux = ligne.split('**');
    for (var i = 0; i < morceaux.length; i++) {
      if (morceaux[i].isEmpty) continue;
      spans.add(TextSpan(
        text: morceaux[i],
        style: i.isOdd ? base.copyWith(fontWeight: FontWeight.w700) : base,
      ));
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final base = style ?? Theme.of(context).textTheme.bodyMedium ?? const TextStyle();
    final lignes = texte.replaceAll('\r', '').split('\n');
    final enfants = <Widget>[];

    for (final brute in lignes) {
      final ligne = brute.trimRight();
      if (ligne.trim().isEmpty) {
        enfants.add(const SizedBox(height: 6));
        continue;
      }
      final puce = RegExp(r'^\s*([-•*])\s+').firstMatch(ligne);
      if (puce != null) {
        enfants.add(Padding(
          padding: const EdgeInsets.only(left: 4, top: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('•  ', style: base),
              Expanded(child: Text.rich(TextSpan(children: _spans(ligne.substring(puce.end), base)))),
            ],
          ),
        ));
      } else {
        enfants.add(Text.rich(TextSpan(children: _spans(ligne.replaceAll(RegExp(r'^#+\s*'), ''), base))));
      }
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: enfants);
  }
}
