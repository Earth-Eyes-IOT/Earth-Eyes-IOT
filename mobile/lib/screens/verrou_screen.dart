import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';

/// Empreinte digitale (ou code du téléphone si l'empreinte échoue).
class Verrou {
  static final _auth = LocalAuthentication();

  /// Vrai si le téléphone a une empreinte, un visage ou un code de verrouillage.
  static Future<bool> disponible() async {
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  static Future<bool> deverrouiller() async {
    try {
      return await _auth.authenticate(
        localizedReason: 'Déverrouiller Earth-Eyes',
        options: const AuthenticationOptions(stickyAuth: true),
      );
    } catch (_) {
      return false;
    }
  }
}

/// Écran affiché par-dessus l'application tant que l'empreinte n'est pas validée.
class VerrouScreen extends StatefulWidget {
  final VoidCallback onDeverrouille;
  final VoidCallback onDeconnexion;

  const VerrouScreen({super.key, required this.onDeverrouille, required this.onDeconnexion});

  @override
  State<VerrouScreen> createState() => _VerrouScreenState();
}

class _VerrouScreenState extends State<VerrouScreen> {
  bool _attente = false;

  @override
  void initState() {
    super.initState();
    // Demande l'empreinte dès l'ouverture.
    WidgetsBinding.instance.addPostFrameCallback((_) => _essayer());
  }

  Future<void> _essayer() async {
    if (_attente) return;
    setState(() => _attente = true);
    final ok = await Verrou.deverrouiller();
    if (!mounted) return;
    setState(() => _attente = false);
    if (ok) widget.onDeverrouille();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline, size: 40, color: theme.colorScheme.primary),
                const SizedBox(height: 12),
                Text('Earth-Eyes est verrouillé', style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
                const SizedBox(height: 40),
                // Pas d'infobulle : cet écran est affiché au-dessus du navigateur de l'application.
                IconButton.filled(
                  iconSize: 56,
                  padding: const EdgeInsets.all(20),
                  onPressed: _attente ? null : _essayer,
                  icon: const Icon(Icons.fingerprint),
                ),
                const SizedBox(height: 12),
                Text('Touchez pour déverrouiller', style: theme.textTheme.bodyMedium),
                const SizedBox(height: 40),
                TextButton(onPressed: widget.onDeconnexion, child: const Text('Changer de compte')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
