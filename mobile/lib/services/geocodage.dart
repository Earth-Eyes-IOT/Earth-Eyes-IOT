import 'dart:convert';

import 'package:http/http.dart' as http;

/// Adresse lisible d'une position GPS (service gratuit OpenStreetMap Nominatim).
/// Renvoie null sans Internet ou si rien n'est trouvé : l'adresse est un plus, jamais bloquante.
Future<String?> adresseDe(double latitude, double longitude) async {
  try {
    final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
      'format': 'jsonv2',
      'lat': '$latitude',
      'lon': '$longitude',
      'zoom': '17',
      'accept-language': 'fr',
    });
    // Nominatim demande que chaque application s'identifie.
    final r = await http
        .get(uri, headers: {'User-Agent': 'EarthEyesIoT/1.0 (application mobile, projet etudiant)'})
        .timeout(const Duration(seconds: 8));
    if (r.statusCode != 200) return null;
    final json = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    final a = (json['address'] as Map?)?.cast<String, dynamic>() ?? {};
    String? premier(List<String> cles) {
      for (final c in cles) {
        final v = a[c];
        if (v is String && v.trim().isNotEmpty) return v;
      }
      return null;
    }

    final lieu = premier(['road', 'square', 'hamlet', 'neighbourhood', 'suburb', 'village', 'farm']);
    final ville = premier(['city', 'town', 'village', 'municipality', 'county', 'state']);
    final pays = premier(['country']);
    final morceaux = <String>[
      if (lieu != null) lieu,
      if (ville != null && ville != lieu) ville,
      if (pays != null) pays,
    ];
    if (morceaux.isEmpty) return json['display_name'] as String?;
    return morceaux.join(', ');
  } catch (_) {
    return null;
  }
}
