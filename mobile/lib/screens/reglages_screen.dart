import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import '../services/auth_service.dart';
import 'verrou_screen.dart';

/// Réglages : mode simulation et adresse du serveur, sans recompiler l'application.
class ReglagesScreen extends StatefulWidget {
  /// Appelé après l'enregistrement, pour reconnecter l'application avec les nouveaux réglages.
  final VoidCallback onEnregistre;

  const ReglagesScreen({super.key, required this.onEnregistre});

  @override
  State<ReglagesScreen> createState() => _ReglagesScreenState();
}

enum _EtatTest { aucun, enCours, reussi, echoue }

class _ReglagesScreenState extends State<ReglagesScreen> {
  late bool _simulation = Config.donneesSimulees;
  late ThemeMode _apparence = Config.theme;
  late bool _empreinte = Config.empreinte;
  late final _adresse = TextEditingController(text: Config.apiBaseUrl);
  _EtatTest _test = _EtatTest.aucun;
  String _messageTest = '';

  @override
  void dispose() {
    _adresse.dispose();
    super.dispose();
  }

  Future<void> _changerEmpreinte(bool active) async {
    if (active) {
      if (!await Verrou.disponible()) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ajoutez d\'abord une empreinte ou un code dans les paramètres du téléphone.')),
        );
        return;
      }
      // Vérifie que l'empreinte fonctionne avant de l'activer.
      if (!await Verrou.deverrouiller()) return;
    }
    await Config.enregistrerEmpreinte(active);
    if (mounted) setState(() => _empreinte = active);
  }

  Future<void> _deconnexion() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Se déconnecter ?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Se déconnecter')),
        ],
      ),
    );
    if (ok == true) await ServiceAuth.actuel?.deconnexion();
  }

  Future<void> _tester() async {
    final adresse = Config.normaliserAdresse(_adresse.text);
    setState(() {
      _test = _EtatTest.enCours;
      _messageTest = '';
    });
    try {
      final jeton = await ServiceAuth.actuel?.jeton().catchError((_) => null);
      final r = await http.get(
        Uri.parse('$adresse/nodes'),
        headers: {if (jeton != null) 'Authorization': 'Bearer $jeton'},
      ).timeout(const Duration(seconds: 5));
      if (!mounted) return;
      setState(() {
        _test = r.statusCode >= 200 && r.statusCode < 300 ? _EtatTest.reussi : _EtatTest.echoue;
        _messageTest = _test == _EtatTest.reussi
            ? 'Serveur joignable.'
            : 'Le serveur répond, mais avec l\'erreur ${r.statusCode}.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _test = _EtatTest.echoue;
        _messageTest = 'Serveur injoignable. Vérifiez l\'adresse IP, le port, et que le téléphone '
            'est sur le même Wi-Fi que le PC.';
      });
    }
  }

  Future<void> _enregistrer() async {
    await Config.enregistrer(simulation: _simulation, adresse: _adresse.text, apparence: _apparence);
    if (!mounted) return;
    Navigator.of(context).pop();
    widget.onEnregistre();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Réglages')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (ServiceAuth.actuel?.utilisateur != null) _CarteCompte(
            utilisateur: ServiceAuth.actuel!.utilisateur!,
            onDeconnexion: _deconnexion,
          ),
          const SizedBox(height: 8),
          Card(
            child: SwitchListTile(
              secondary: const Icon(Icons.fingerprint),
              title: const Text('Empreinte'),
              subtitle: const Text('Demandée à l\'ouverture'),
              value: _empreinte,
              onChanged: _changerEmpreinte,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: SwitchListTile(
              title: const Text('Données simulées'),
              subtitle: Text(_simulation
                  ? 'L\'application fonctionne seule, sans serveur ni capteurs.'
                  : 'L\'application utilise le serveur et les vrais capteurs.'),
              value: _simulation,
              onChanged: (v) => setState(() => _simulation = v),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Serveur', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    'Adresse IP du PC qui fait tourner le serveur FastAPI, avec le port (souvent 8000).',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _adresse,
                    enabled: !_simulation,
                    keyboardType: TextInputType.url,
                    onChanged: (_) => setState(() => _messageTest = ''),
                    decoration: const InputDecoration(
                      labelText: 'Adresse du serveur',
                      hintText: 'http://192.168.1.20:8000',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: _simulation || _test == _EtatTest.enCours ? null : _tester,
                        icon: _test == _EtatTest.enCours
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.wifi_tethering),
                        label: const Text('Tester la connexion'),
                      ),
                    ],
                  ),
                  if (_messageTest.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          _test == _EtatTest.reussi ? Icons.check_circle : Icons.error_outline,
                          color: _test == _EtatTest.reussi ? Colors.green : theme.colorScheme.error,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: Text(_messageTest, style: theme.textTheme.bodyMedium)),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text('Temps réel : ${Config.normaliserAdresse(_adresse.text).replaceFirst(RegExp(r'^http'), 'ws')}/ws/live',
                      style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Apparence', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<ThemeMode>(
                      segments: const [
                        ButtonSegment(value: ThemeMode.light, label: Text('Clair'), icon: Icon(Icons.light_mode_outlined)),
                        ButtonSegment(value: ThemeMode.dark, label: Text('Sombre'), icon: Icon(Icons.dark_mode_outlined)),
                        ButtonSegment(value: ThemeMode.system, label: Text('Téléphone'), icon: Icon(Icons.phone_android)),
                      ],
                      selected: {_apparence},
                      onSelectionChanged: (s) => setState(() => _apparence = s.first),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const Icon(Icons.notifications_active_outlined),
              title: const Text('Notifications'),
              subtitle: const Text('Sujet Firebase : alertes-${Config.parcelle}'),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _enregistrer,
            icon: const Icon(Icons.save),
            label: const Text('Enregistrer'),
          ),
        ],
      ),
    );
  }
}

class _CarteCompte extends StatelessWidget {
  final Utilisateur utilisateur;
  final VoidCallback onDeconnexion;

  const _CarteCompte({required this.utilisateur, required this.onDeconnexion});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final initiale = utilisateur.nomAffiche.isEmpty ? '?' : utilisateur.nomAffiche[0].toUpperCase();
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: theme.colorScheme.primaryContainer,
              foregroundImage: utilisateur.photo != null ? NetworkImage(utilisateur.photo!) : null,
              child: Text(initiale, style: theme.textTheme.titleMedium),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(utilisateur.nomAffiche, style: theme.textTheme.titleMedium, overflow: TextOverflow.ellipsis),
                  if (utilisateur.email != null)
                    Text(utilisateur.email!, style: theme.textTheme.bodySmall, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: onDeconnexion,
              icon: const Icon(Icons.logout),
              label: const Text('Sortir'),
            ),
          ],
        ),
      ),
    );
  }
}
