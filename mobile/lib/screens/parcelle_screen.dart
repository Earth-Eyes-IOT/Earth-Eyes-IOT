import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../models/parcelle.dart';
import '../services/api_service.dart';
import '../services/geocodage.dart';
import '../theme.dart';
import '../widgets/carte_localisation.dart';

/// Description de la parcelle : culture, sol, surfaces et position GPS.
class ParcelleScreen extends StatefulWidget {
  final ApiService api;
  final Parcelle parcelle;

  const ParcelleScreen({super.key, required this.api, required this.parcelle});

  @override
  State<ParcelleScreen> createState() => _ParcelleScreenState();
}

class _ParcelleScreenState extends State<ParcelleScreen> {
  final _formulaire = GlobalKey<FormState>();
  late final _nom = TextEditingController(text: widget.parcelle.nom);
  late final _autreCulture = TextEditingController(
    text: culturesProposees.contains(widget.parcelle.culture) ? '' : (widget.parcelle.culture ?? ''),
  );
  late final _surfaceTotale = TextEditingController(text: _texte(widget.parcelle.surfaceTotaleM2));
  late final _surfaceIrriguee = TextEditingController(text: _texte(widget.parcelle.surfaceIrrigueeM2));
  late final _latitude = TextEditingController(text: widget.parcelle.latitude?.toStringAsFixed(6) ?? '');
  late final _longitude = TextEditingController(text: widget.parcelle.longitude?.toStringAsFixed(6) ?? '');

  late String? _culture = culturesProposees.contains(widget.parcelle.culture)
      ? widget.parcelle.culture
      : (widget.parcelle.culture == null ? null : 'Autre');
  late String? _typeSol = widget.parcelle.typeSol;
  late String? _adresse = widget.parcelle.adresse;
  final _carte = MapController();
  bool _localisation = false;
  bool _enregistrement = false;
  int _rechercheAdresse = 0;

  static String _texte(double? v) =>
      v == null ? '' : (v == v.roundToDouble() ? v.round().toString() : v.toString().replaceAll('.', ','));

  static double? _nombre(String t) => double.tryParse(t.trim().replaceAll(',', '.').replaceAll(' ', ''));

  @override
  void dispose() {
    for (final c in [_nom, _autreCulture, _surfaceTotale, _surfaceIrriguee, _latitude, _longitude]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Place le repère, recentre la carte et cherche l'adresse.
  void _placer(double lat, double lon, {bool recentrer = false}) {
    setState(() {
      _latitude.text = lat.toStringAsFixed(6);
      _longitude.text = lon.toStringAsFixed(6);
      _adresse = null;
    });
    if (recentrer) _carte.move(LatLng(lat, lon), 17);
    final numero = ++_rechercheAdresse;
    adresseDe(lat, lon).then((a) {
      // Ignore une réponse arrivée après un nouveau déplacement du repère.
      if (mounted && numero == _rechercheAdresse) setState(() => _adresse = a);
    });
  }

  void _signaler(String texte) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texte)));

  Future<void> _maPosition() async {
    setState(() => _localisation = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _signaler('Activez la localisation du téléphone.');
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        _signaler('Autorisez la localisation pour Earth-Eyes dans les paramètres.');
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)),
      );
      _placer(position.latitude, position.longitude, recentrer: true);
      _signaler('Position trouvée (à ${position.accuracy.round()} m près).');
    } catch (e) {
      _signaler('Position introuvable. Réessayez dehors ou saisissez-la.');
    } finally {
      if (mounted) setState(() => _localisation = false);
    }
  }

  Future<void> _enregistrer() async {
    if (!_formulaire.currentState!.validate()) return;
    final culture = _culture == 'Autre' ? _autreCulture.text.trim() : _culture;
    final parcelle = Parcelle(
      nom: _nom.text.trim().isEmpty ? 'Ma parcelle' : _nom.text.trim(),
      culture: (culture == null || culture.isEmpty) ? null : culture,
      surfaceTotaleM2: _nombre(_surfaceTotale.text),
      surfaceIrrigueeM2: _nombre(_surfaceIrriguee.text),
      typeSol: _typeSol,
      latitude: _nombre(_latitude.text),
      longitude: _nombre(_longitude.text),
      adresse: _adresse,
    );
    setState(() => _enregistrement = true);
    var serveurAJour = true;
    try {
      await widget.api.enregistrerParcelle(parcelle);
    } catch (_) {
      // La parcelle est gardée sur le téléphone ; le serveur sera mis à jour au prochain enregistrement.
      serveurAJour = false;
    }
    if (!mounted) return;
    setState(() => _enregistrement = false);
    if (!serveurAJour) _signaler('Enregistré sur le téléphone. Serveur injoignable pour le moment.');
    Navigator.of(context).pop(parcelle);
  }

  String? _validerSurface(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    final n = _nombre(v);
    if (n == null || n <= 0) return 'Nombre invalide';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Ma parcelle')),
      body: Form(
        key: _formulaire,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            _Section(
              icone: Icons.label_outline,
              titre: 'Nom',
              child: TextFormField(
                controller: _nom,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(hintText: 'Ex. : Champ du nord', border: OutlineInputBorder()),
              ),
            ),
            _Section(
              icone: Icons.eco_outlined,
              titre: 'Culture',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final c in [...culturesProposees, 'Autre'])
                        ChoiceChip(
                          label: Text(c),
                          selected: _culture == c,
                          onSelected: (s) => setState(() => _culture = s ? c : null),
                        ),
                    ],
                  ),
                  if (_culture == 'Autre') ...[
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _autreCulture,
                      decoration: const InputDecoration(hintText: 'Quelle culture ?', border: OutlineInputBorder()),
                    ),
                  ],
                ],
              ),
            ),
            _Section(
              icone: Icons.landscape_outlined,
              titre: 'Type de sol',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final e in typesSol.entries)
                    ChoiceChip(
                      label: Text(e.value),
                      selected: _typeSol == e.key,
                      onSelected: (s) => setState(() => _typeSol = s ? e.key : null),
                    ),
                ],
              ),
            ),
            _Section(
              icone: Icons.square_foot,
              titre: 'Surfaces',
              child: Column(
                children: [
                  TextFormField(
                    controller: _surfaceTotale,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    validator: _validerSurface,
                    decoration: const InputDecoration(
                      labelText: 'Surface totale',
                      suffixText: 'm²',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _surfaceIrriguee,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    validator: (v) {
                      final erreur = _validerSurface(v);
                      if (erreur != null) return erreur;
                      final irriguee = _nombre(v ?? '');
                      final totale = _nombre(_surfaceTotale.text);
                      if (irriguee != null && totale != null && irriguee > totale) return 'Plus grande que la surface totale';
                      return null;
                    },
                    decoration: const InputDecoration(
                      labelText: 'Surface à arroser',
                      suffixText: 'm²',
                      helperText: 'La zone suivie par les capteurs',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            _Section(
              icone: Icons.place_outlined,
              titre: 'Position',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: CarteParcelle(
                      controleur: _carte,
                      latitude: _nombre(_latitude.text),
                      longitude: _nombre(_longitude.text),
                      hauteur: 220,
                      onTap: (lat, lon) => _placer(lat, lon),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(Icons.touch_app_outlined, size: 16, color: theme.colorScheme.onSurfaceVariant),
                      const SizedBox(width: 6),
                      Expanded(child: Text('Touchez la carte pour placer la parcelle', style: theme.textTheme.bodySmall)),
                    ],
                  ),
                  if (_nombre(_latitude.text) != null) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(Icons.location_on, size: 18, color: Couleurs.critique),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _adresse ?? '${_latitude.text}, ${_longitude.text}',
                            style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    onPressed: _localisation ? null : _maPosition,
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    icon: _localisation
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.my_location),
                    label: Text(_localisation ? 'Recherche…' : 'Utiliser ma position'),
                  ),
                  Theme(
                    data: theme.copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text('Saisir les coordonnées', style: theme.textTheme.bodyMedium),
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _latitude,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                                onChanged: (_) => setState(() => _adresse = null),
                                validator: (v) {
                                  if (v == null || v.trim().isEmpty) return null;
                                  final n = _nombre(v);
                                  return n == null || n < -90 || n > 90 ? 'Invalide' : null;
                                },
                                decoration: const InputDecoration(labelText: 'Latitude', border: OutlineInputBorder()),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextFormField(
                                controller: _longitude,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                                onChanged: (_) => setState(() => _adresse = null),
                                validator: (v) {
                                  if (v == null || v.trim().isEmpty) return null;
                                  final n = _nombre(v);
                                  return n == null || n < -180 || n > 180 ? 'Invalide' : null;
                                },
                                decoration: const InputDecoration(labelText: 'Longitude', border: OutlineInputBorder()),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () {
                              final lat = _nombre(_latitude.text);
                              final lon = _nombre(_longitude.text);
                              if (lat != null && lon != null) _placer(lat, lon, recentrer: true);
                            },
                            icon: const Icon(Icons.map_outlined),
                            label: const Text('Afficher sur la carte'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _enregistrement ? null : _enregistrer,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              icon: _enregistrement
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.check),
              label: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final IconData icone;
  final String titre;
  final Widget child;

  const _Section({required this.icone, required this.titre, required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icone, size: 20, color: Couleurs.olive),
                const SizedBox(width: 8),
                Text(titre, style: theme.textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}
