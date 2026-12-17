import 'package:flutter/material.dart';

import '../services/auth_service.dart';

/// Écran de connexion : e-mail et mot de passe, ou compte Google.
class ConnexionScreen extends StatefulWidget {
  final ServiceAuth auth;

  const ConnexionScreen({super.key, required this.auth});

  @override
  State<ConnexionScreen> createState() => _ConnexionScreenState();
}

class _ConnexionScreenState extends State<ConnexionScreen> {
  final _formulaire = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _motDePasse = TextEditingController();
  final _confirmation = TextEditingController();
  bool _inscription = false;
  bool _masque = true;
  bool _attente = false;
  String? _erreur;

  @override
  void dispose() {
    _email.dispose();
    _motDePasse.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _executer(Future<void> Function() action) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _attente = true;
      _erreur = null;
    });
    try {
      await action();
    } on ErreurAuth catch (e) {
      if (mounted) setState(() => _erreur = e.message);
    } catch (e) {
      if (mounted) setState(() => _erreur = 'Une erreur est survenue. Réessayez.');
    } finally {
      if (mounted) setState(() => _attente = false);
    }
  }

  void _valider() {
    if (!_formulaire.currentState!.validate()) return;
    _executer(() async {
      if (_inscription) {
        await widget.auth.inscriptionEmail(_email.text, _motDePasse.text);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Compte créé. Un e-mail de vérification vous a été envoyé.')),
          );
        }
      } else {
        await widget.auth.connexionEmail(_email.text, _motDePasse.text);
      }
    });
  }

  Future<void> _motDePasseOublie() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() => _erreur = 'Saisissez d\'abord votre e-mail, puis appuyez sur « Mot de passe oublié ».');
      return;
    }
    await _executer(() async {
      await widget.auth.motDePasseOublie(email);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Un lien de réinitialisation a été envoyé à $email.')),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formulaire,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 76,
                        height: 76,
                        decoration: BoxDecoration(color: theme.colorScheme.primary, shape: BoxShape.circle),
                        child: Icon(Icons.eco, size: 40, color: theme.colorScheme.onPrimary),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text('Earth-Eyes IoT', textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
                    const SizedBox(height: 4),
                    Text(
                      _inscription ? 'Créez votre compte pour suivre la parcelle.' : 'Connectez-vous pour suivre la parcelle.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 28),
                    TextFormField(
                      controller: _email,
                      enabled: !_attente,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'E-mail',
                        prefixIcon: Icon(Icons.mail_outline),
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) {
                        final t = (v ?? '').trim();
                        if (t.isEmpty) return 'Saisissez votre e-mail.';
                        if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)) return 'Adresse e-mail invalide.';
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _motDePasse,
                      enabled: !_attente,
                      obscureText: _masque,
                      autofillHints: [_inscription ? AutofillHints.newPassword : AutofillHints.password],
                      textInputAction: _inscription ? TextInputAction.next : TextInputAction.done,
                      onFieldSubmitted: (_) => _inscription ? null : _valider(),
                      decoration: InputDecoration(
                        labelText: 'Mot de passe',
                        prefixIcon: const Icon(Icons.lock_outline),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          tooltip: _masque ? 'Afficher' : 'Masquer',
                          icon: Icon(_masque ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                          onPressed: () => setState(() => _masque = !_masque),
                        ),
                      ),
                      validator: (v) {
                        final t = v ?? '';
                        if (t.isEmpty) return 'Saisissez votre mot de passe.';
                        if (_inscription && t.length < 8) return 'Au moins 8 caractères.';
                        if (_inscription && !RegExp(r'\d').hasMatch(t)) return 'Ajoutez au moins un chiffre.';
                        return null;
                      },
                    ),
                    if (_inscription) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _confirmation,
                        enabled: !_attente,
                        obscureText: _masque,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _valider(),
                        decoration: const InputDecoration(
                          labelText: 'Confirmer le mot de passe',
                          prefixIcon: Icon(Icons.lock_outline),
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) => v != _motDePasse.text ? 'Les mots de passe ne correspondent pas.' : null,
                      ),
                    ],
                    if (!_inscription)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _attente ? null : _motDePasseOublie,
                          child: const Text('Mot de passe oublié ?'),
                        ),
                      )
                    else
                      const SizedBox(height: 16),
                    if (_erreur != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.error_outline, color: theme.colorScheme.onErrorContainer, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(_erreur!, style: TextStyle(color: theme.colorScheme.onErrorContainer)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    FilledButton(
                      onPressed: _attente ? null : _valider,
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                      child: _attente
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : Text(_inscription ? 'Créer mon compte' : 'Se connecter'),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        const Expanded(child: Divider()),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text('ou', style: theme.textTheme.bodySmall),
                        ),
                        const Expanded(child: Divider()),
                      ],
                    ),
                    const SizedBox(height: 20),
                    OutlinedButton.icon(
                      onPressed: _attente ? null : () => _executer(widget.auth.connexionGoogle),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                        backgroundColor: theme.colorScheme.surface,
                      ),
                      icon: const _LettreGoogle(),
                      label: const Text('Continuer avec Google'),
                    ),
                    const SizedBox(height: 16),
                    // Wrap : passe à la ligne sur les petits écrans ou avec une grande police.
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(_inscription ? 'Déjà un compte ?' : 'Pas encore de compte ?'),
                        TextButton(
                          onPressed: _attente
                              ? null
                              : () => setState(() {
                                    _inscription = !_inscription;
                                    _erreur = null;
                                    _formulaire.currentState?.reset();
                                  }),
                          child: Text(_inscription ? 'Se connecter' : 'Créer un compte'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Petit « G » de Google pour le bouton de connexion.
class _LettreGoogle extends StatelessWidget {
  const _LettreGoogle();

  @override
  Widget build(BuildContext context) {
    return const Text(
      'G',
      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF4285F4)),
    );
  }
}
