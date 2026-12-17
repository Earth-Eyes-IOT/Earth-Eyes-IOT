import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../models/chat.dart';
import '../services/api_service.dart';
import '../widgets/lecteur_audio.dart';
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

  /// Durée maximale d'un message vocal.
  static const _dureeMaxVocal = Duration(seconds: 60);

  /// Question envoyée avec une photo quand l'utilisateur n'a rien écrit.
  static const _questionPhoto = 'Analyse cette photo de ma plante : y a-t-il une maladie, un ravageur ou une carence ? '
      'Que dois-je faire ?';

  final _messages = <MessageChat>[];
  final _saisie = TextEditingController();
  final _defilement = ScrollController();
  bool _attente = false;

  /// Photo choisie, pas encore envoyée.
  PieceJointe? _image;

  /// Créé au premier message vocal seulement.
  AudioRecorder? _enregistreurCree;
  AudioRecorder get _enregistreur => _enregistreurCree ??= AudioRecorder();
  bool _enregistrement = false;
  DateTime? _debutEnregistrement;
  Timer? _chrono;

  @override
  void initState() {
    super.initState();
    _saisie.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _chrono?.cancel();
    _enregistreurCree?.dispose();
    _saisie.dispose();
    _defilement.dispose();
    super.dispose();
  }

  void _signaler(String texte) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texte)));
  }

  Future<void> _choisirPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text('Photo d\'une feuille malade'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Prendre une photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choisir dans la galerie'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      // Photo réduite : suffisante pour l'analyse, rapide à envoyer.
      final fichier = await ImagePicker().pickImage(source: source, maxWidth: 1280, maxHeight: 1280, imageQuality: 80);
      if (fichier == null) return;
      final octets = await fichier.readAsBytes();
      final png = fichier.path.toLowerCase().endsWith('.png');
      setState(() => _image = PieceJointe(octets: octets, type: png ? 'image/png' : 'image/jpeg', chemin: fichier.path));
    } catch (e) {
      _signaler('Impossible d\'ouvrir ${source == ImageSource.camera ? 'l\'appareil photo' : 'la galerie'}.');
    }
  }

  Future<void> _demarrerVocal() async {
    try {
      if (!await _enregistreur.hasPermission()) {
        _signaler('Autorisez le micro dans les paramètres du téléphone pour envoyer un message vocal.');
        return;
      }
      final dossier = await getTemporaryDirectory();
      final chemin = '${dossier.path}/vocal_${DateTime.now().millisecondsSinceEpoch}.wav';
      // WAV mono 16 kHz : format lu directement par le modèle de l'agent.
      await _enregistreur.start(
        const RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1),
        path: chemin,
      );
      setState(() {
        _enregistrement = true;
        _debutEnregistrement = DateTime.now();
      });
      _chrono = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (!mounted) return;
        if (_dureeVocal >= _dureeMaxVocal) {
          _terminerVocal(envoyer: true);
        } else {
          setState(() {});
        }
      });
    } catch (e) {
      _signaler('Impossible de démarrer l\'enregistrement.');
    }
  }

  Duration get _dureeVocal =>
      _debutEnregistrement == null ? Duration.zero : DateTime.now().difference(_debutEnregistrement!);

  Future<void> _terminerVocal({required bool envoyer}) async {
    if (!_enregistrement) return;
    _chrono?.cancel();
    final duree = _dureeVocal;
    setState(() => _enregistrement = false);
    try {
      if (!envoyer) {
        await _enregistreur.cancel();
        return;
      }
      final chemin = await _enregistreur.stop();
      if (chemin == null) return;
      if (duree < const Duration(seconds: 1)) {
        _signaler('Message trop court : appuyez sur le micro, parlez, puis appuyez sur Envoyer.');
        return;
      }
      final octets = await XFile(chemin).readAsBytes();
      await _envoyer(audio: PieceJointe(octets: octets, type: 'audio/wav', chemin: chemin, duree: duree));
    } catch (e) {
      _signaler('L\'enregistrement a échoué.');
    }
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

  Future<void> _envoyer({String? texte, PieceJointe? audio}) async {
    final question = (texte ?? _saisie.text).trim();
    final image = _image;
    if ((question.isEmpty && image == null && audio == null) || _attente) return;
    final historique = List<MessageChat>.of(_messages);
    setState(() {
      _messages.add(MessageChat(role: RoleMessage.utilisateur, texte: question, image: image, audio: audio));
      _saisie.clear();
      _image = null;
      _attente = true;
    });
    _descendre();

    try {
      final reponse = await widget.api.envoyerQuestion(
        question.isEmpty && image != null ? _questionPhoto : question,
        historique,
        image: image,
        audio: audio,
      );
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
                ? _Accueil(suggestions: _suggestions, onChoix: (s) => _envoyer(texte: s))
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
                      child: ActionChip(label: Text(s), onPressed: () => _envoyer(texte: s)),
                    ),
                ],
              ),
            ),
          if (_image != null) _ApercuPhoto(image: _image!, onRetirer: () => setState(() => _image = null)),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 8, 8),
              child: _enregistrement ? _barreEnregistrement(theme) : _barreSaisie(theme),
            ),
          ),
        ],
      ),
    );
  }
}

extension on _AssistantScreenState {
  Widget _barreSaisie(ThemeData theme) {
    final peutEnvoyer = _saisie.text.trim().isNotEmpty || _image != null;
    return Row(
      children: [
        IconButton(
          tooltip: 'Envoyer une photo',
          onPressed: _attente ? null : _choisirPhoto,
          icon: const Icon(Icons.add_photo_alternate_outlined),
        ),
        Expanded(
          child: TextField(
            controller: _saisie,
            enabled: !_attente,
            minLines: 1,
            maxLines: 4,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _envoyer(),
            decoration: InputDecoration(
              hintText: _image != null ? 'Question (facultatif)' : 'Écrivez votre question',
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
        if (peutEnvoyer)
          IconButton.filled(
            tooltip: 'Envoyer',
            onPressed: _attente ? null : () => _envoyer(),
            icon: const Icon(Icons.send),
          )
        else
          IconButton.filled(
            tooltip: 'Enregistrer un message vocal',
            onPressed: _attente ? null : _demarrerVocal,
            icon: const Icon(Icons.mic),
          ),
      ],
    );
  }

  Widget _barreEnregistrement(ThemeData theme) {
    final d = _dureeVocal;
    final temps = '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
    return Row(
      children: [
        IconButton(
          tooltip: 'Annuler',
          onPressed: () => _terminerVocal(envoyer: false),
          icon: Icon(Icons.delete_outline, color: theme.colorScheme.error),
        ),
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: theme.colorScheme.error, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Text(temps, style: theme.textTheme.titleMedium),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            'Je vous écoute…',
            style: theme.textTheme.bodySmall,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        IconButton.filled(
          tooltip: 'Envoyer le message vocal',
          onPressed: () => _terminerVocal(envoyer: true),
          icon: const Icon(Icons.send),
        ),
      ],
    );
  }
}

/// Photo choisie, affichée au-dessus de la zone de saisie avant l'envoi.
class _ApercuPhoto extends StatelessWidget {
  final PieceJointe image;
  final VoidCallback onRetirer;

  const _ApercuPhoto({required this.image, required this.onRetirer});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(image.octets, width: 72, height: 72, fit: BoxFit.cover),
              ),
              Positioned(
                top: -8,
                right: -8,
                child: IconButton.filledTonal(
                  tooltip: 'Retirer la photo',
                  visualDensity: VisualDensity.compact,
                  iconSize: 16,
                  onPressed: onRetirer,
                  icon: const Icon(Icons.close),
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Photo prête ✓',
              style: Theme.of(context).textTheme.bodySmall,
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
          'Posez vos questions sur votre parcelle.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_photo_alternate_outlined, size: 18, color: theme.colorScheme.primary),
            const SizedBox(width: 6),
            Flexible(child: Text('Envoyez une photo de feuille', style: theme.textTheme.bodySmall)),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.mic, size: 18, color: theme.colorScheme.primary),
            const SizedBox(width: 6),
            Flexible(child: Text('Ou parlez au micro', style: theme.textTheme.bodySmall)),
          ],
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
              if (message.image != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(message.image!.octets, height: 180, fit: BoxFit.cover),
                ),
                if (message.texte.isNotEmpty) const SizedBox(height: 8),
              ],
              if (message.audio?.chemin != null)
                LecteurAudio(chemin: message.audio!.chemin!, duree: message.audio!.duree, couleur: couleurTexte),
              if (message.texte.isNotEmpty)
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
            Text('L\'assistant réfléchit…', style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
