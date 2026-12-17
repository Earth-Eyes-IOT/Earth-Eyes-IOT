import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme.dart';

/// Centre du Maroc, utilisé tant que la parcelle n'a pas de position.
const _centreMaroc = LatLng(31.8, -7.1);

/// Carte OpenStreetMap avec un repère sur la parcelle.
/// [onTap] : si fourni, toucher la carte déplace le repère (écran « Ma parcelle »).
class CarteParcelle extends StatelessWidget {
  final double? latitude;
  final double? longitude;
  final double hauteur;
  final void Function(double latitude, double longitude)? onTap;
  final MapController? controleur;

  const CarteParcelle({
    super.key,
    required this.latitude,
    required this.longitude,
    this.hauteur = 180,
    this.onTap,
    this.controleur,
  });

  @override
  Widget build(BuildContext context) {
    final point = latitude != null && longitude != null ? LatLng(latitude!, longitude!) : null;
    final interactive = onTap != null;
    return SizedBox(
      height: hauteur,
      child: FlutterMap(
        mapController: controleur,
        options: MapOptions(
          initialCenter: point ?? _centreMaroc,
          initialZoom: point == null ? 5 : 16,
          // Carte de l'accueil figée (le défilement de la page reste fluide) ;
          // carte de l'écran « Ma parcelle » déplaçable.
          interactionOptions: InteractionOptions(
            flags: interactive ? InteractiveFlag.all & ~InteractiveFlag.rotate : InteractiveFlag.none,
          ),
          onTap: interactive ? (_, p) => onTap!(p.latitude, p.longitude) : null,
        ),
        children: [
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'ma.eartheyes.earth_eyes_iot',
          ),
          if (point != null)
            MarkerLayer(
              markers: [
                Marker(
                  point: point,
                  width: 44,
                  height: 44,
                  alignment: Alignment.topCenter,
                  child: const Icon(Icons.location_on, size: 44, color: Couleurs.critique),
                ),
              ],
            ),
          const SimpleAttributionWidget(source: Text('OpenStreetMap')),
        ],
      ),
    );
  }
}

/// Petite fenêtre de l'accueil : carte, adresse et bouton « Itinéraire ».
class FenetreLocalisation extends StatelessWidget {
  final double latitude;
  final double longitude;
  final String? adresse;
  final VoidCallback? onModifier;

  const FenetreLocalisation({
    super.key,
    required this.latitude,
    required this.longitude,
    this.adresse,
    this.onModifier,
  });

  Future<void> _itineraire(BuildContext context) async {
    final uri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$latitude,$longitude');
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication).catchError((_) => false);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible d\'ouvrir Maps.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final texteAdresse = adresse ?? '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            onTap: onModifier,
            child: AbsorbPointer(child: CarteParcelle(latitude: latitude, longitude: longitude, hauteur: 150)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
            child: Row(
              children: [
                const Icon(Icons.place_outlined, color: Couleurs.olive, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    texteAdresse,
                    style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  onPressed: () => _itineraire(context),
                  icon: const Icon(Icons.directions, size: 18),
                  label: const Text('Itinéraire'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
