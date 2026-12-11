import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/chat.dart';
import '../services/api_service.dart';
import '../widgets/texte_formate.dart';

/// Discussion avec l'agent IA de la parcelle.
class AssistantScreen extends StatefulWidget {
  final ApiService api;

  const AssistantScreen({super.key, required this.api});

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  static const _suggestions = [
    'Est-ce que je dois arroser ?',
    'Quel est le risque de maladies ?',
    'Y a-t-il des anomalies ?',
    'Compare les capteurs avec SMAP',
    'Démarre la pompe',
  ];

  final _messages = <MessageChat>[];
  final _saisie = TextEditingController();
  final _defilement = ScrollController();
  bool _attente = false;

  @override
  void dispose() {
    _saisie.dispose();
    _defilement.dispose();
    super.dispose();
  }

  void _descendre() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_defilement.hasClients) {
        _defilement.animateTo(
          _defilement.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _envoyer([String? texte]) async {
    final question = (texte ?? _saisie.text).trim();
    if (question.isEmpty || _attente) return;
    final historique = List<MessageChat>.of(_messages);
    setState(() {
      _messages.add(MessageChat(role: RoleMessage.utilisateur, texte: question));
      _saisie.clear();
      _attente = true;
    });
    _descendre();

    try {
      final reponse = await widget.api.envoyerQuestion(question, historique);
      if (!mounted) return;
      setState(() => _messages.add(MessageChat.depuisReponse(reponse)));
    } catch (e) {
      if (!mounted) return;
      setState(() => _messages.add(MessageChat(
            role: RoleMessage.assistant,
            texte: 'Je n\'arrive pas à joindre le serveur. Vérifiez la connexion puis réessayez.',
          )));
    } finally {
      if (mounted) setState(() => _attente = false);
      _descendre();
    }
  }

  Future<void> _traiterAction(MessageChat message, bool confirme) async {
    setState(() => message.actionTraitee = true);
    if (!confirme) {
      setState(() => _messages.add(MessageChat(role: RoleMessage.assistant, texte: 'D\'accord, je ne fais rien.')));
      _descendre();
      return;
    }
    final marche = (message.donneesAction?['action'] ?? 'ON') == 'ON';
    try {
      await widget.api.commanderPompe(marche);
      if (!mounted) return;
      setState(() => _messages.add(MessageChat(
            role: RoleMessage.assistant,
            texte: marche ? '**Pompe démarrée.** Je surveille l\'humidité du sol.' : '**Pompe arrêtée.**',
          )));
    } catch (e) {
      if (!mounted) return;
      setState(() => _messages.add(MessageChat(
            role: RoleMessage.assistant,
            texte: 'La commande a échoué : ${e.toString().replaceFirst('Exception: ', '')}',
          )));
    }
    _descendre();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Assistant'),
        actions: [
          if (_messages.isNotEmpty)
            IconButton(
              tooltip: 'Nouvelle conversation',
              icon: const Icon(Icons.refresh),
              onPressed: _attente ? null : () => setState(_messages.clear),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _messages.isEmpty
                ? _Accueil(suggestions: _suggestions, onChoix: _envoyer)
                : ListView.builder(
                    controller: _defilement,
                    padding: const EdgeInsets.all(12),
                    itemCount: _messages.length + (_attente ? 1 : 0),
                    itemBuilder: (context, i) {
                      if (i == _messages.length) return const _Reflexion();
                      final m = _messages[i];
                      return _Bulle(
                        message: m,
                        onAction: m.action == 'confirmer_pompe' && !m.actionTraitee
                            ? (confirme) => _traiterAction(m, confirme)
                            : null,
                      );
                    },
                  ),
          ),
          if (_messages.isNotEmpty && !_attente)
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final s in _suggestions)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ActionChip(label: Text(s), onPressed: () => _envoyer(s)),
                    ),
                ],
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _saisie,
                      enabled: !_attente,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _envoyer(),
                      decoration: InputDecoration(
                        hintText: 'Posez une question sur la parcelle…',
                        filled: true,
                        fillColor: theme.colorScheme.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide(color: theme.colorScheme.outlineVariant),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide(color: theme.colorScheme.outlineVariant),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton.filled(
                    tooltip: 'Envoyer',
                    onPressed: _attente ? null : () => _envoyer(),
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Accueil extends StatelessWidget {
  final List<String> suggestions;
  final ValueChanged<String> onChoix;

  const _Accueil({required this.suggestions, required this.onChoix});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 24),
        Center(
          child: Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(color: theme.colorScheme.primary, shape: BoxShape.circle),
            child: Icon(Icons.eco, size: 42, color: theme.colorScheme.onPrimary),
          ),
        ),
        const SizedBox(height: 12),
        Text('Assistant de la parcelle', textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(
          'Il s\'appuie sur les capteurs de la maquette, les modèles de prévision et les données NASA.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 24),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [for (final s in suggestions) ActionChip(label: Text(s), onPressed: () => onChoix(s))],
        ),
      ],
    );
  }
}

class _Bulle extends StatelessWidget {
  final MessageChat message;
  final ValueChanged<bool>? onAction;

  const _Bulle({required this.message, this.onAction});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final utilisateur = message.role == RoleMessage.utilisateur;
    final fond = utilisateur ? theme.colorScheme.primary : theme.colorScheme.surface;
    final couleurTexte = utilisateur ? theme.colorScheme.onPrimary : theme.colorScheme.onSurface;

    return Align(
      alignment: utilisateur ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.85),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: fond,
            border: utilisateur ? null : Border.all(color: theme.colorScheme.outlineVariant),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(utilisateur ? 16 : 4),
              bottomRight: Radius.circular(utilisateur ? 4 : 16),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TexteFormate(message.texte, style: theme.textTheme.bodyMedium?.copyWith(color: couleurTexte)),
              if (message.outils.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final o in message.outils)
                      Tooltip(
                        message: o.resume.isEmpty ? o.nom : o.resume,
                        child: Chip(
                          visualDensity: VisualDensity.compact,
                          avatar: Icon(o.succes ? Icons.build_circle_outlined : Icons.error_outline, size: 16),
                          label: Text(o.libelle, style: theme.textTheme.labelSmall),
                        ),
                      ),
                  ],
                ),
              ],
              if (onAction != null) ...[
                const SizedBox(height: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FilledButton(onPressed: () => onAction!(true), child: const Text('Confirmer')),
                    const SizedBox(width: 8),
                    OutlinedButton(onPressed: () => onAction!(false), child: const Text('Annuler')),
                  ],
                ),
              ],
              const SizedBox(height: 4),
              Text(
                DateFormat.Hm('fr_FR').format(message.instant),
                style: theme.textTheme.labelSmall?.copyWith(color: couleurTexte.withAlpha(150)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Reflexion extends StatelessWidget {
  const _Reflexion();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          border: Border.all(color: theme.colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 10),
            Text('L\'assistant consulte les capteurs…', style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
